"""Shared settings for the load and validation scripts: paths, database
connection and the list of source files in foreign-key load order."""

from __future__ import annotations

import os
from pathlib import Path

import psycopg

ROOT = Path(__file__).resolve().parents[1]
RAW_DIR = ROOT / "data" / "raw"
SQL_DIR = ROOT / "sql"
DOCS_DIR = ROOT / "docs"

# (table, csv file, columns in CSV order). Parents come before children so
# foreign keys are satisfied during the load.
TABLES: list[tuple[str, str, list[str]]] = [
    ("product_category_name_translation", "product_category_name_translation.csv",
     ["product_category_name", "product_category_name_english"]),
    ("customers", "olist_customers_dataset.csv",
     ["customer_id", "customer_unique_id", "customer_zip_code_prefix",
      "customer_city", "customer_state"]),
    ("geolocation", "olist_geolocation_dataset.csv",
     ["geolocation_zip_code_prefix", "geolocation_lat", "geolocation_lng",
      "geolocation_city", "geolocation_state"]),
    ("sellers", "olist_sellers_dataset.csv",
     ["seller_id", "seller_zip_code_prefix", "seller_city", "seller_state"]),
    ("products", "olist_products_dataset.csv",
     ["product_id", "product_category_name", "product_name_lenght",
      "product_description_lenght", "product_photos_qty", "product_weight_g",
      "product_length_cm", "product_height_cm", "product_width_cm"]),
    ("orders", "olist_orders_dataset.csv",
     ["order_id", "customer_id", "order_status", "order_purchase_timestamp",
      "order_approved_at", "order_delivered_carrier_date",
      "order_delivered_customer_date", "order_estimated_delivery_date"]),
    ("order_items", "olist_order_items_dataset.csv",
     ["order_id", "order_item_id", "product_id", "seller_id",
      "shipping_limit_date", "price", "freight_value"]),
    ("order_payments", "olist_order_payments_dataset.csv",
     ["order_id", "payment_sequential", "payment_type",
      "payment_installments", "payment_value"]),
    ("order_reviews", "olist_order_reviews_dataset.csv",
     ["review_id", "order_id", "review_score", "review_comment_title",
      "review_comment_message", "review_creation_date",
      "review_answer_timestamp"]),
]


def _read_dotenv() -> dict[str, str]:
    """Read KEY=VALUE pairs from .env if it exists (no extra dependency)."""
    env_file = ROOT / ".env"
    values: dict[str, str] = {}
    if env_file.exists():
        for line in env_file.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                key, value = line.split("=", 1)
                values[key.strip()] = value.strip().strip('"').strip("'")
    return values


def connect() -> psycopg.Connection:
    """Open a connection using environment variables, then .env, then defaults."""
    dotenv = _read_dotenv()

    def setting(name: str, default: str) -> str:
        return os.environ.get(name) or dotenv.get(name) or default

    return psycopg.connect(
        host=setting("POSTGRES_HOST", "localhost"),
        port=setting("POSTGRES_PORT", "5432"),
        user=setting("POSTGRES_USER", "olist"),
        password=setting("POSTGRES_PASSWORD", "olist"),
        dbname=setting("POSTGRES_DB", "olist"),
    )
