"""Generate a small synthetic copy of the 9 Olist CSVs (same file names, columns and quirks).

Used by CI to build the whole warehouse without the real Kaggle data:
duplicate reviews, a UTF-8 BOM in the translation file, products without category,
a category missing from the translation table, multi-line review comments and
orders paid with more than one method.

Usage: python tests/make_fixture.py data/raw
"""
import sys, uuid, random
from pathlib import Path
import pandas as pd, numpy as np
out = Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(3); random.seed(3)
uid = lambda: uuid.UUID(int=random.getrandbits(128)).hex
states = ["SP", "RJ", "MG", "RS", "BA", "PE"]
zips = [f"{z:05d}" for z in rng.integers(1000, 99999, 60)]
cats = ["beleza_saude", "informatica_acessorios", "cama_mesa_banho", "pc_gamer", ""]
pd.DataFrame({"product_category_name": ["beleza_saude", "informatica_acessorios", "cama_mesa_banho"],
              "product_category_name_english": ["health_beauty", "computers_accessories", "bed_bath_table"]}
             ).to_csv(out / "product_category_name_translation.csv", index=False, encoding="utf-8-sig")
products = pd.DataFrame({"product_id": [uid() for _ in range(40)]})
products["product_category_name"] = rng.choice(cats, 40)
products["product_name_lenght"] = 40; products["product_description_lenght"] = 300
products["product_photos_qty"] = np.where(rng.random(40) < 0.1, None, 2)
products["product_weight_g"] = rng.integers(100, 9000, 40)
for c in ["product_length_cm", "product_height_cm", "product_width_cm"]: products[c] = rng.integers(5, 60, 40)
products.to_csv(out / "olist_products_dataset.csv", index=False)
sellers = pd.DataFrame({"seller_id": [uid() for _ in range(12)], "seller_zip_code_prefix": rng.choice(zips, 12).astype(int),
                        "seller_city": "sao paulo", "seller_state": rng.choice(states, 12)})
sellers.to_csv(out / "olist_sellers_dataset.csv", index=False)
persons = [uid() for _ in range(300)]
orders, customers, items, pays, revs = [], [], [], [], []
for k in range(500):
    oid, cid, person = uid(), uid(), random.choice(persons)
    customers.append((cid, person, int(rng.choice(zips)), "  rio de janeiro ", random.choice(states).lower()))
    t = pd.Timestamp("2016-10-01") + pd.Timedelta(days=int(rng.integers(0, 700)), hours=int(rng.integers(0, 23)))
    status = rng.choice(["delivered"] * 18 + ["canceled", "shipped"])
    est = t + pd.Timedelta(days=int(rng.integers(10, 30)))
    deliv = t + pd.Timedelta(days=int(rng.integers(3, 40))) if status == "delivered" else None
    f = lambda x: "" if x is None else x.strftime("%Y-%m-%d %H:%M:%S")
    orders.append((oid, cid, status, f(t), f(t + pd.Timedelta(hours=2)), f(t + pd.Timedelta(days=2)) if deliv else "", f(deliv), f(est)))
    for n in range(1, int(rng.integers(1, 4)) + 1):
        items.append((oid, n, random.choice(products.product_id), random.choice(sellers.seller_id), f(t + pd.Timedelta(days=5)),
                      round(float(rng.uniform(10, 500)), 2), round(float(rng.uniform(5, 60)), 2)))
    tot = round(float(rng.uniform(20, 900)), 2)
    pays.append((oid, 1, random.choice(["credit_card", "boleto"]), int(rng.integers(1, 10)), tot))
    if k % 10 == 0: pays.append((oid, 2, "voucher", 1, 15.0))
    if status == "delivered":
        revs.append((uid(), oid, int(rng.integers(1, 6)), "", "muito bom,\nchegou rápido" if k % 3 else "", f(t), f(t + pd.Timedelta(days=1))))
        if k % 25 == 0: revs.append((uid(), oid, 1, "", "", f(t), f(t + pd.Timedelta(days=3))))  # duplicate review
pd.DataFrame(orders, columns=["order_id", "customer_id", "order_status", "order_purchase_timestamp", "order_approved_at",
    "order_delivered_carrier_date", "order_delivered_customer_date", "order_estimated_delivery_date"]).to_csv(out / "olist_orders_dataset.csv", index=False)
pd.DataFrame(customers, columns=["customer_id", "customer_unique_id", "customer_zip_code_prefix", "customer_city", "customer_state"]).to_csv(out / "olist_customers_dataset.csv", index=False)
pd.DataFrame(items, columns=["order_id", "order_item_id", "product_id", "seller_id", "shipping_limit_date", "price", "freight_value"]).to_csv(out / "olist_order_items_dataset.csv", index=False)
pd.DataFrame(pays, columns=["order_id", "payment_sequential", "payment_type", "payment_installments", "payment_value"]).to_csv(out / "olist_order_payments_dataset.csv", index=False)
pd.DataFrame(revs, columns=["review_id", "order_id", "review_score", "review_comment_title", "review_comment_message", "review_creation_date", "review_answer_timestamp"]).to_csv(out / "olist_order_reviews_dataset.csv", index=False)
geo = pd.DataFrame({"geolocation_zip_code_prefix": np.repeat([int(z) for z in zips], 3), "geolocation_lat": rng.uniform(-30, -5, 180),
                    "geolocation_lng": rng.uniform(-60, -35, 180), "geolocation_city": "x", "geolocation_state": "SP"})
geo.to_csv(out / "olist_geolocation_dataset.csv", index=False)
print("ok")
