# Olist E-Commerce Analysis in SQL

**A PostgreSQL analysis of ~100k Brazilian marketplace orders (2016–2018) covering delivery performance, customer satisfaction, seller quality, retention and growth, built as a reproducible raw → clean → mart pipeline.**

---

## Executive summary

Scope: 96,470 delivered orders from 93,350 customers and 2,970 selling sellers. Trend and cohort figures use the complete months Jan 2017 – Aug 2018 (13,179,778 BRL item revenue). Every number below comes from a query in [`sql/analysis/`](sql/analysis/); the outputs are pasted in the matching [`findings/`](findings/) file.

1. **Late delivery is strongly associated with bad reviews.** Orders arriving 8+ days late average **1.70 stars** (79.29% are 1–2 stars), against **4.29 stars** for orders arriving early. Late orders are 6.65% of reviewed orders but receive **32.45% of all 1–2 star reviews**, and the gap holds inside each of the top 5 categories (−1.90 to −2.22 stars). [Q02](findings/q02_late_delivery_vs_reviews.md)
2. **Delivery reliability depends heavily on region.** The national late rate is **6.77%**, but **21.41%** in Alagoas and **12.72%** across the Northeast, against 6.12% in the Southeast. Rio de Janeiro (12.11% late) alone produces **22.88% of all late orders**. [Q01](findings/q01_delivery_performance.md)
3. **Revenue is concentrated in a few sellers, and some of them underperform.** The top 20% of sellers generate **82.29% of revenue**. Among sellers with ≥50 orders, **41 high-revenue sellers** with poor scores or high late rates hold **25.92%** of that group's revenue; their average review is 3.87, against 4.22 for their peers. [Q03](findings/q03_revenue_concentration.md), [Q04](findings/q04_seller_quality.md)
4. **Almost nobody comes back.** **97.00%** of customers ordered once. The repeat rate is **3.00%** (2.16% excluding same-day orders), and only **0.48%** of a monthly cohort buys again the next month. Growth depended on acquiring new customers. [Q05](findings/q05_repeat_customers.md), [Q06](findings/q06_cohort_retention.md)
5. **Growth came from volume, and it stalled in 2018.** Jan–Aug 2018 vs Jan–Aug 2017: orders **+139.9%**, revenue **+141.1%**, AOV **+0.5%**. The 3-month rolling average of orders peaked at 6,876 (Mar 2018) and eased to 6,201 by Aug 2018. [Q10](findings/q10_mom_growth.md)

All findings describe **correlations** in observational data. Confounders are discussed in each findings file.

### All analyses

| # | Question | Headline |
|---|---|---|
| [Q01](findings/q01_delivery_performance.md) | Delivery performance by state and month | 6.77% late nationally; spikes to 18.96% in Mar 2018 |
| [Q02](findings/q02_late_delivery_vs_reviews.md) | Late delivery vs reviews | 4.29 stars early → 1.70 stars at 8+ days late |
| [Q03](findings/q03_revenue_concentration.md) | Revenue concentration (Pareto) | Top 20% of sellers = 82.29% of revenue |
| [Q04](findings/q04_seller_quality.md) | Seller quality scorecard | 41 high-revenue sellers flagged for poor experience |
| [Q05](findings/q05_repeat_customers.md) | Repeat customers | 3.00% repeat rate; 1.04% return to the same seller |
| [Q06](findings/q06_cohort_retention.md) | Monthly cohort retention | 0.48% month-1, 0.23% month-6 retention |
| [Q07](findings/q07_freight_economics.md) | Freight economics | Freight = 22.71% of item price in the North vs 15.19% in the Southeast |
| [Q08](findings/q08_payments.md) | Payments and installments | 66.83% of card orders use installments; more installments go with larger orders |
| [Q09](findings/q09_rfm_segmentation.md) | RFM segmentation | One-time high spenders (new + at risk) hold 29.26% + 28.87% of revenue |
| [Q10](findings/q10_mom_growth.md) | Month-over-month growth | Orders +139.9% YoY with flat AOV; 2018 plateau |

## Business recommendations

1. **Fix delivery where it hurts most.** Start carrier/route reviews in RJ (by volume) and the Northeast (by rate), and add capacity before known peaks (Black Friday, Feb–Mar). (Q01, Q02)
2. **Notify customers proactively when an order is at risk of being late**, and A/B test whether this limits the review-score drop. (Q02)
3. **Hold service-level reviews with the 41 flagged high-revenue sellers**, starting with those that are both late and low-rated, and include late rate and review score in seller ranking. (Q04)
4. **Treat retention as an experiment, not an assumption.** Test a platform-level second-purchase offer about 30 days after delivery, aimed at "New high value" customers, and a win-back campaign for the 13,790 "At risk high value" customers, each against a control group. (Q05, Q06, Q09)
5. **Reduce the freight burden in the North/Northeast** by recruiting regional sellers (same-state shipping costs 12.97% of price vs 18.29% interstate) and by reviewing shipping thresholds for low-price, bulky categories. (Q07)
6. **Investigate the 2018 plateau** (acquisition spend, seller supply, delivery problems) and report growth on rolling averages, not single months. (Q10)

## Skills demonstrated

- **SQL (PostgreSQL 16):** multi-table `INNER`/`LEFT` joins with explicit grain control; CTE pipelines; window functions (`RANK`, `ROW_NUMBER`, `NTILE`, `LAG`, `LEAD`, running `SUM() OVER`, rolling `AVG() OVER (ROWS BETWEEN …)`); `FILTER` aggregates for pivots; `percentile_cont`; `corr`; anti-joins with `NOT EXISTS`; date arithmetic for cohorts; a haversine distance calculation in SQL.
- **Data modelling:** raw → clean → mart layers, primary and foreign keys, an explicit grain for every view, documented business rules ([data dictionary](docs/data_dictionary.md)).
- **Data quality:** reproducible load with row-count reconciliation, null, duplicate and orphan checks ([validation report](docs/validation_report.md)); handling of per-order customer ids, multi-row payments, duplicate reviews, untranslated categories, duplicated geolocation and incomplete months; deterministic tie-breaking so results are identical on every run.
- **Business analysis:** KPI definition, Pareto, cohort and RFM analysis, correlation-based conclusions with stated confounders, and recommendations tied to evidence.
- **BI preparation:** dashboard marts, CSV exports and a [Power BI dashboard spec](docs/dashboard_spec.md).

## Data model (ERD)

```mermaid
erDiagram
    CUSTOMERS ||--|| ORDERS : "customer_id (1 per order)"
    ORDERS ||--o{ ORDER_ITEMS : contains
    ORDERS ||--o| ORDER_PAYMENTS : "paid by (aggregated)"
    ORDERS ||--o{ PAYMENT_LINES : "paid by (lines)"
    ORDERS ||--o| ORDER_REVIEWS : "reviewed (latest)"
    PRODUCTS ||--o{ ORDER_ITEMS : "sold as"
    SELLERS ||--o{ ORDER_ITEMS : sells
    GEOLOCATION ||--o{ CUSTOMERS : zip_code_prefix
    GEOLOCATION ||--o{ SELLERS : zip_code_prefix
    STATE_REGION ||--o{ CUSTOMERS : state
    STATE_REGION ||--o{ SELLERS : state

    CUSTOMERS {
        varchar customer_id PK
        varchar customer_unique_id "real customer"
        varchar zip_code_prefix
        char state
    }
    ORDERS {
        varchar order_id PK
        varchar customer_id FK
        text order_status
        timestamp purchased_at
        timestamp delivered_customer_at
        timestamp estimated_delivery_at
        boolean is_late
    }
    ORDER_ITEMS {
        varchar order_id PK
        smallint order_item_id PK
        varchar product_id FK
        varchar seller_id FK
        numeric price
        numeric freight_value
    }
    ORDER_PAYMENTS {
        varchar order_id PK
        numeric payment_total
        text primary_payment_type
        smallint credit_card_installments
    }
    PAYMENT_LINES {
        varchar order_id PK
        smallint payment_sequential PK
        text payment_type
        numeric payment_value
    }
    ORDER_REVIEWS {
        varchar order_id PK
        varchar review_id
        smallint review_score
    }
    PRODUCTS {
        varchar product_id PK
        text category "English"
        int weight_g
    }
    SELLERS {
        varchar seller_id PK
        varchar zip_code_prefix
        char state
    }
    GEOLOCATION {
        varchar zip_code_prefix PK
        float lat
        float lng
    }
    STATE_REGION {
        char state PK
        text region
    }
```

The diagram shows the `clean` schema. The `raw` schema mirrors the 9 source CSVs; see the [data dictionary](docs/data_dictionary.md) for every column, grain and caveat.

## Repository structure

```
.
├── data/raw/                     # source CSVs (not committed; download from Kaggle)
├── docs/
│   ├── data_dictionary.md        # clean tables: grain, columns, caveats
│   ├── dashboard_spec.md         # Power BI pages, visuals, marts, filters
│   └── validation_report.md      # raw-load checks (row counts, nulls, duplicates, orphans)
├── exports/                      # mart views as CSV for Power BI
├── findings/                     # one write-up per question (q01-q10)
├── scripts/
│   ├── common.py                 # connection settings, file list
│   ├── load_data.py              # builds raw, clean and mart schemas
│   ├── validate_load.py          # writes docs/validation_report.md
│   └── export_marts.py           # writes exports/*.csv
├── sql/
│   ├── 00_schema.sql             # raw tables, keys
│   ├── 01_clean_views.sql        # clean layer
│   ├── 02_dashboard_marts.sql    # mart layer
│   ├── analysis/                 # q01-q10 analysis queries
│   └── validation/raw_checks.sql # data quality checks
├── docker-compose.yml
├── requirements.txt
└── .env.example
```

## How to run

Prerequisites: Docker, Python 3.10+, and the 9 CSV files from the [Kaggle dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) extracted into `data/raw/`.

```bash
docker compose up -d                 # PostgreSQL 16 on localhost:5432
pip install -r requirements.txt      # psycopg
python scripts/load_data.py          # load CSVs, build clean + mart layers (~15 s)
```

Optional: `python scripts/validate_load.py` rebuilds the validation report and `python scripts/export_marts.py` re-exports the dashboard CSVs. Run any analysis file with psql:

```bash
docker compose exec db psql -U olist -d olist -f /sql/analysis/q01_delivery_performance.sql
```

Default credentials are `olist` / `olist` / database `olist`. Copy `.env.example` to `.env` to change them or the port.

## Limitations

- **Correlation, not causation.** The data is observational. Late orders, regions, categories and sellers differ in many ways at once, and the findings note the main confounders.
- **Lateness is measured against Olist's own estimate**, which appears to include a large buffer (non-late orders arrive 13.5 days early on average).
- **No cost, margin, carrier or marketing data**, so revenue is item price (not profit), and the causes of delivery spikes or the 2018 plateau cannot be identified.
- **Sample and time window.** The public dataset is a sample of Olist orders covering about two years. Repeat and retention rates may be understated if customers bought through other channels.
- **Excluded months.** 2016-09, 2016-10, 2016-12, 2018-09 and 2018-10 are incomplete and excluded from trend and cohort analysis (2016-11 has no orders).
- **Reviews are per order.** In multi-seller orders every seller shares the same review. Where an order has several reviews, the latest one is used.

## Data source and licence

Data: [Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce), published on Kaggle by Olist and licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/). The raw data is not redistributed in this repository. The exported mart CSVs are derived from it and fall under the same licence.
