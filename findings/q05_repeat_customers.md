# Q05 · Repeat customers

**Business question:** How many customers buy more than once, on the platform overall and from the same seller? Which sellers retain customers best and worst?

**SQL:** [`sql/analysis/q05_repeat_customers.sql`](../sql/analysis/q05_repeat_customers.sql)

## Approach
- Customer = `customer_unique_id`. `customer_id` is unique per order and would show a 0% repeat rate.
- Population: delivered orders. A repeat customer has 2+ distinct orders. A stricter version also requires purchases on 2+ different days, to exclude same-day split checkouts.
- Time to second order uses `LEAD()` over each customer's orders.
- Same-seller repeat rate = share of a seller's customers with 2+ orders from **that** seller. Only sellers with ≥100 customers are ranked.

## Key results

**Platform-level repeat rate**

| customers | repeat_customers | repeat_rate_pct | repeat_customers_different_day | repeat_rate_different_day_pct | pct_orders_from_repeat_customers |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 93,350 | 2,801 | 3.00 | 2,015 | 2.16 | 6.14 |

**Orders per customer**

| orders_per_customer | customers | pct_of_customers |
| --- | ---: | ---: |
| 1 | 90,549 | 97.00 |
| 2 | 2,573 | 2.76 |
| 3 | 181 | 0.19 |
| 4+ | 47 | 0.05 |

**Time from first to second order**

| repeat_customers | second_order_same_day | median_days_to_second_order | avg_days_to_second_order | second_order_within_1_90_days | second_order_after_90_days |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 2,801 | 829 | 29 | 81.2 | 1,079 | 893 |

**Same-seller repeat rate (sellers with ≥100 customers)**

| sellers_with_100plus_customers | pooled_same_seller_repeat_pct | median_seller_repeat_pct | sellers_with_zero_repeat | sellers_with_5pct_plus_repeat |
| ---: | ---: | ---: | ---: | ---: |
| 207 | 1.04 | 0.60 | 65 | 3 |

**Best and worst sellers by same-seller repeat rate**

| list | rank_in_list | seller_id | main_category | customers | repeat_customers | repeat_rate_pct |
| --- | ---: | --- | --- | ---: | ---: | ---: |
| best | 1 | d91fb3b7d041e83b64a00a3edfb37e4f | home_appliances | 481 | 36 | 7.48 |
| best | 2 | 0ea22c1cfbdc755f86b9b54b39c16043 | fashion_bags_accessories | 219 | 14 | 6.39 |
| best | 3 | 7e1fb0a3ebfb01ffb3a7dae98bf3238d | health_beauty | 145 | 8 | 5.52 |
| best | 4 | 76d5af76d0271110f9af36c92573f765 | sports_leisure | 122 | 6 | 4.92 |
| best | 5 | c3cfdc648177fdbbbb35635a37472c53 | sports_leisure | 266 | 11 | 4.14 |
| best | 6 | e5a3438891c0bfdb9394643f95273d8e | fashion_bags_accessories | 209 | 7 | 3.35 |
| best | 7 | 25c5c91f63607446a97b143d2d535d31 | computers_accessories | 150 | 5 | 3.33 |
| best | 8 | c70c1b0d8ca86052f45a432a38b73958 | health_beauty | 252 | 8 | 3.17 |
| best | 9 | f457c46070d02cadd8a68551231220dd | computers_accessories | 189 | 6 | 3.17 |
| best | 10 | 4d6d651bd7684af3fffabd5f08d12e5a | sports_leisure | 350 | 11 | 3.14 |
| worst | 1 | 46dc3b2cc0980fb8ec44634e21d2718e | toys | 503 | 0 | 0.00 |
| worst | 2 | c826c40d7b19f62a09e2d7c5e7295ee2 | uncategorized | 346 | 0 | 0.00 |
| worst | 3 | 7e93a43ef30c4f03f38b393420bc753a | watches_gifts | 319 | 0 | 0.00 |
| worst | 4 | 37515688008a7a40ac93e3b2e4ab203f | consoles_games | 227 | 0 | 0.00 |
| worst | 5 | f7ba60f8c3f99e7ee4042fdef03b70c4 | health_beauty | 218 | 0 | 0.00 |
| worst | 6 | 8d956fec2e4337affcb520f56fd8cbfd | sports_leisure | 210 | 0 | 0.00 |
| worst | 7 | 7040e82f899a04d1b434b795a43b4617 | audio | 208 | 0 | 0.00 |
| worst | 8 | 6edacfd9f9074789dad6d62ba7950b9c | furniture_decor | 205 | 0 | 0.00 |
| worst | 9 | 4830e40640734fc1c52cd21127c341d4 | housewares | 204 | 0 | 0.00 |
| worst | 10 | 7178f9f4dd81dcef02f62acdf8151e01 | health_beauty | 202 | 0 | 0.00 |

## Insights
1. **Repeat purchasing is very low.** 97.00% of customers placed exactly one delivered order, and the repeat rate is 3.00%. On the stricter "different day" definition it is 2.16%. Repeat customers produce 6.14% of orders.
2. **Many "repeats" are not true return visits.** 829 of 2,801 repeat customers placed their second order on the same day as the first, which is likely a split basket. Among the rest, second orders come a median of 29 days after the first (one value for all repeat customers, including same-day ones).
3. **Hardly any customers come back to the same seller.** The pooled same-seller repeat rate is 1.04%. 65 of the 207 large sellers had no returning customer at all, and only 3 reach 5%. The best (a home_appliances seller at 7.48%) is an outlier.

## What this means for the business
Olist's growth in this period came almost entirely from **new customers**, not from existing ones buying again. Three consequences:
- Customer lifetime value is close to the value of a single order, so the cost to acquire a customer has to be recovered on the first purchase.
- Loyalty programmes at the seller level are unlikely to work on their own, because customers do not return to the same seller.
- The low rate may partly be a **data effect**. The dataset covers a sample of Olist orders and about two years, and purchases through other channels are not visible. It should be read as "low repeat within this dataset", not as a measured lifetime value.

## Recommendations
- **Test post-purchase re-engagement at the platform level** (e.g. a follow-up offer about 30 days after delivery, close to the median time to a second order), and measure the uplift against a holdout group.
- **Make the first order count.** Given Q02, on-time delivery and a good first experience are the main levers available. A poor first experience leaves no second chance if there is no second order anyway.

## Limitations
- Delivered orders only. Customers whose only order was canceled are not counted.
- Short observation window: customers who first bought in mid-2018 had only a few months to return.
- `customer_unique_id` is Olist's de-duplicated key. It may still miss the same person using different details.
