# 🏗️ E-Commerce Data Warehouse in PostgreSQL (Olist)

[![build & data tests](https://github.com/Gbllgh/olist-data-warehouse/actions/workflows/build-and-test.yml/badge.svg)](https://github.com/Gbllgh/olist-data-warehouse/actions/workflows/build-and-test.yml)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-336791)
![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)

> A layered data warehouse (raw → staging → star schema → business marts) built in pure SQL from the 9 raw tables of a real Brazilian marketplace, with automated data quality tests and a one-command Docker setup.

## 📌 Business Problem
Raw e-commerce exports are spread across 9 files with different grains (orders, items, payments, reviews...), duplicated reviews and inconsistent text. Analysts lose time re-joining them for every question. A dimensional model gives one trusted, fast, easy-to-query source for BI tools.

## 📊 Data
[Brazilian E-Commerce Public Dataset by Olist (Kaggle)](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce): ~100k real anonymised orders (2016–2018) with customers, sellers, products, payments, reviews and geolocation.

## 🔄 Architecture
```
 9 CSVs ─► raw (all TEXT) ─► staging (typed, cleaned, deduplicated) ─► dw (star schema) ─► marts (views) ─► BI
                                                                                     └─► tests (PASS/FAIL)
```

## 🧱 Star Schema
```mermaid
erDiagram
    dim_date      ||--o{ fact_orders      : purchase_date_key
    dim_customer  ||--o{ fact_orders      : customer_key
    fact_orders   ||--|{ fact_order_items : order_id
    dim_date      ||--o{ fact_order_items : purchase_date_key
    dim_customer  ||--o{ fact_order_items : customer_key
    dim_seller    ||--o{ fact_order_items : seller_key
    dim_product   ||--o{ fact_order_items : product_key

    fact_orders {
        text order_id PK
        int purchase_date_key FK
        int customer_key FK
        numeric items_value
        numeric payment_value
        text main_payment_type
        numeric delivery_days
        bool is_late
        int review_score
    }
    fact_order_items {
        text order_id PK
        int order_item_id PK
        int product_key FK
        int seller_key FK
        numeric price
        numeric freight_value
    }
    dim_customer {
        int customer_key PK
        text customer_unique_id
        text state
    }
    dim_product {
        int product_key PK
        text category_en
        text weight_class
    }
    dim_seller {
        int seller_key PK
        text seller_id
        text state
    }
    dim_date {
        int date_key PK
        date date
        text year_month
    }
```

Two facts at different grains: **items** (what was sold, by whom) and **orders** (payment, delivery, review), because payments and reviews belong to the order, not to each item.

## 🧹 Data Issues Handled
| Issue | Solution |
|---|---|
| `customer_id` changes on every order | Customer dimension built on `customer_unique_id` (real person) |
| Some orders have more than one review | Keep the latest answered review (`ROW_NUMBER`) |
| Multiple coordinates per zip code | Averaged to one point per zip prefix |
| Products without a category / missing translation | `unknown` / fallback to the Portuguese name |
| Orders paid with several methods | Main method = highest value; number of methods kept |
| UTF-8 BOM in the translation file | Stripped on load |
| Zip codes lose leading zeros | `LPAD(..., 5, '0')` |

## 📈 Marts (business views)
| View | Answers |
|---|---|
| `marts.monthly_sales` | GMV, orders, average ticket, freight % per month |
| `marts.category_performance` | Revenue, price, freight, review and lateness by category |
| `marts.seller_scorecard` | Seller ranking with review and late-delivery rate |
| `marts.delivery_by_state` | Delivery time vs promise by state |
| `marts.review_vs_delay` | How lateness affects review scores |
| `marts.repeat_customers` | Repeat purchase rate |

## ✅ Data Quality Tests
`sql/06_tests.sql` reconciles the warehouse with the raw data (row counts, revenue and payment totals), checks keys, ranges and duplicates, and returns **PASS/FAIL** for each test.

## 💡 Insights (real data, 99,441 orders)

![review vs delay](images/review_vs_delay.png)

- **Delivery delay is the #1 driver of bad reviews.** On-time orders average 4.3★ with 9% bad reviews (1–2★). Orders 8+ days late average **1.7★ with 78% bad reviews**. Late orders are only 6.8% of deliveries but generate **~32% of all bad reviews**.
- **The promised date is very conservative.** On average delivery takes 12.6 days against 23.7 promised, which explains the low late rate. It may also hurt conversion at checkout.
- **Geography matters.** São Paulo customers receive orders in 8.8 days; Roraima, Amapá and Amazonas wait 26–29 days. Alagoas has the highest late rate (21%).
- **Almost no repeat customers:** only **3.0%** of the 94,990 buying customers ordered more than once. Note that this is only visible because the customer dimension uses `customer_unique_id`; with `customer_id` it would be 0%.
- **Black Friday 2017** was the best month (R$ 1.0M GMV, 7,423 orders). The business grew ~8× between Jan 2017 and mid-2018.
- Credit card pays 75% of orders, boleto 20%.
- Top categories by revenue: health & beauty, watches & gifts, bed/bath/table. Furniture and housewares pay the most freight (~23% of item value).

![GMV](images/monthly_gmv.png)
![delivery by state](images/delivery_by_state.png)

**Recommendations:** (1) give priority logistics to orders at risk of being late, because satisfaction collapses after the promised date; (2) test tighter delivery promises in the Southeast to improve conversion; (3) launch a second-purchase programme, since retention is almost non-existent.

## 🧪 Continuous Integration
GitHub Actions ([workflow](.github/workflows/build-and-test.yml)) starts a PostgreSQL 16 service, generates a **small synthetic copy of the 9 Olist files** ([`tests/make_fixture.py`](tests/make_fixture.py), with the same quirks: duplicate reviews, a BOM, missing categories, multi-line comments), builds the whole warehouse and fails if any of the 10 data quality tests returns `FAIL`. The real dataset was also rebuilt from scratch: 10/10 PASS.

## ▶️ How to Run
```bash
git clone https://github.com/Gbllgh/olist-data-warehouse.git
cd olist-data-warehouse
# 1. download the 9 CSVs from Kaggle into data/raw/
# 2. build everything (Postgres 16 on port 55433):
docker compose up -d
docker logs -f olist_dw      # watch the build and the test results
```
Without Docker: see the comment at the top of `build_warehouse.sql`.

## 📁 Structure
```
├── .github/workflows/build-and-test.yml   # CI: Postgres service + full build on synthetic data
├── sql/
│   ├── 01_raw_tables.sql   02_load.sql   03_staging.sql
│   └── 04_dw.sql           05_marts.sql  06_tests.sql
├── src/make_charts.py      # README charts from the marts
├── tests/make_fixture.py   # synthetic copy of the 9 Olist CSVs (used by CI)
├── images/                 # charts used in this README
├── build_warehouse.sql     # runs everything locally
├── docker-compose.yml      # PostgreSQL 16 on port 55433
└── data/raw/               # Kaggle CSVs (not versioned)
```

## 📜 Data License
[Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce), licensed **CC BY-NC-SA 4.0**. It is not redistributed here; download it from Kaggle. Code is MIT-licensed.

## 👤 Author
**Gustavo Ballogh**: [LinkedIn](https://www.linkedin.com/in/gustavo-ballogh/) · gustavoballogh@gmail.com
