# Q07 · Freight economics

**Business question:** How large is shipping cost relative to the product price, and where (customer region, state, category, distance) does freight hurt most?

**SQL:** [`sql/analysis/q07_freight_economics.sql`](../sql/analysis/q07_freight_economics.sql)

## Approach
- Item-level grain: items of delivered orders, joined to the customer (orders), product category and seller.
- `freight_pct_of_price = sum(freight) / sum(price)` is the headline ratio. The **median item-level ratio** is also shown, because cheap items with high freight are hidden by a ratio of sums.
- Seller-to-customer distance is the haversine (straight-line) distance between zip-prefix centroids from the de-duplicated geolocation table.
- `corr()` measures the linear relationship between freight and distance, weight and price.

## Key results

**By customer region**

| customer_region | items | avg_price | avg_freight | freight_pct_of_price | median_item_freight_pct |
| --- | ---: | ---: | ---: | ---: | ---: |
| North | 2,018 | 162.08 | 36.80 | 22.71 | 35.98 |
| Northeast | 10,087 | 148.42 | 32.27 | 21.74 | 32.22 |
| South | 15,879 | 119.77 | 21.18 | 17.68 | 25.96 |
| Center-West | 6,480 | 130.70 | 22.99 | 17.59 | 25.70 |
| Southeast | 75,725 | 114.19 | 17.34 | 15.19 | 21.30 |

**By customer state (8 highest and 3 lowest shown)**

| freight_rank | customer_state | customer_region | items | avg_freight | freight_pct_of_price |
| ---: | --- | --- | ---: | ---: | ---: |
| 1 | RR | North | 46 | 43.09 | 28.08 |
| 2 | MA | Northeast | 800 | 38.49 | 26.32 |
| 3 | RO | North | 273 | 41.33 | 24.70 |
| 4 | AM | North | 163 | 33.31 | 24.51 |
| 5 | SE | Northeast | 375 | 36.57 | 24.24 |
| 6 | PI | Northeast | 523 | 39.12 | 24.15 |
| 7 | TO | North | 310 | 37.44 | 23.98 |
| 8 | AC | North | 91 | 40.05 | 22.88 |
| 25 | DF | Center-West | 2,355 | 21.07 | 16.74 |
| 26 | MS | Center-West | 811 | 23.35 | 16.41 |
| 27 | SP | Southeast | 46,441 | 15.11 | 13.85 |

**By category (categories with ≥1,000 items; 6 highest and 3 lowest shown)**

| freight_rank | category | items | avg_price | avg_freight | freight_pct_of_price |
| ---: | --- | ---: | ---: | ---: | ---: |
| 1 | electronics | 2,729 | 56.81 | 16.74 | 29.46 |
| 2 | office_furniture | 1,668 | 160.76 | 40.20 | 25.01 |
| 3 | furniture_decor | 8,160 | 87.25 | 20.64 | 23.65 |
| 4 | housewares | 6,795 | 90.60 | 21.01 | 23.19 |
| 5 | telephony | 4,430 | 69.95 | 15.65 | 22.38 |
| 6 | luggage_accessories | 1,077 | 128.79 | 27.93 | 21.68 |
| 20 | cool_stuff | 3,718 | 164.12 | 21.91 | 13.35 |
| 21 | consoles_games | 1,089 | 135.91 | 17.53 | 12.90 |
| 22 | watches_gifts | 5,857 | 199.06 | 16.75 | 8.42 |

**Same-state vs interstate shipments**

| route | items | avg_freight | freight_pct_of_price | avg_delivery_days |
| --- | ---: | ---: | ---: | ---: |
| same state | 39,861 | 13.45 | 12.97 | 7.9 |
| interstate | 70,328 | 23.63 | 18.29 | 15.0 |

**By seller-to-customer distance**

| band_order | distance_band | items | avg_freight | freight_pct_of_price | avg_delivery_days |
| ---: | --- | ---: | ---: | ---: | ---: |
| 1 | 0-99 km | 20,479 | 11.76 | 11.81 | 6.5 |
| 2 | 100-499 km | 42,436 | 18.34 | 15.71 | 11.4 |
| 3 | 500-999 km | 29,497 | 21.08 | 17.68 | 14.2 |
| 4 | 1,000-1,999 km | 11,011 | 29.25 | 19.34 | 17.8 |
| 5 | 2,000+ km | 6,229 | 35.92 | 22.72 | 21.0 |

**Correlations (item level)**

| items_with_location | corr_freight_distance | corr_freight_weight | corr_freight_price |
| ---: | ---: | ---: | ---: |
| 109,652 | 0.393 | 0.612 | 0.413 |

## Insights
1. **Freight hurts most in the North and Northeast.** Freight equals 22.71% of item price for North customers and 21.74% for the Northeast, against 15.19% in the Southeast. For the typical (median) North item, freight is 35.98% of the price. São Paulo has the lowest ratio of any state (13.85%).
2. **Distance and weight both relate to freight cost.** Freight rises from 11.76 BRL (11.81% of price) under 100 km to 35.92 BRL (22.72%) beyond 2,000 km, and interstate shipments cost 18.29% of price vs 12.97% within the same state. At item level freight correlates more strongly with weight (0.612) than with distance (0.393). Bulky, heavy goods are expensive to ship regardless of route.
3. **Low-price categories carry the heaviest relative freight.** electronics (average price 56.81) pays 29.46% of price in freight. office_furniture (25.01%) and furniture_decor (23.65%) are heavy/bulky. watches_gifts, a small high-value product, pays only 8.42%.

## Recommendations
- **Encourage regional seller coverage.** Recruiting or promoting sellers located in or near the North/Northeast would shorten routes. Same-state shipments are cheaper (12.97% vs 18.29%) and faster (7.9 vs 15.0 days).
- **Review shipping policy for low-price and bulky categories**, e.g. minimum basket thresholds for free or discounted shipping in electronics/telephony, and freight-inclusive pricing for furniture, so freight is a smaller share of what the customer pays.

## Limitations
- Distance is straight-line between zip centroids, not road distance. 279 customers' zip prefixes have no geolocation, so those items are missing from the distance analysis.
- Freight value is what the customer was charged, not Olist's or the seller's actual carrier cost.
- Small states (RR: 46 items) have unstable ratios. Correlations are linear and do not control for each other (distance and weight are measured separately).
