"""Export every view in schema "mart" to exports/<view>.csv for Power BI.

Uses COPY ... TO STDOUT (CSV with header), so values are written exactly as
PostgreSQL returns them.

Usage
  python scripts/export_marts.py
"""

from __future__ import annotations

from common import ROOT, connect

EXPORT_DIR = ROOT / "exports"
SORT_KEYS = {  # stable row order in the CSV files
    "orders_fact": "purchase_date, order_id",
    "monthly_kpis": "purchase_month",
    "state_kpis": "orders DESC",
    "category_kpis": "revenue_rank, category",
    "seller_scorecard": "revenue_rank, seller_id",
    "delay_review": "delay_bucket_order",
    "cohort_retention": "cohort_month, month_number",
    "rfm_segments": "segment_order",
    "payment_mix": "payment_value DESC",
    "installment_bands": "band_order",
}


def main() -> None:
    EXPORT_DIR.mkdir(exist_ok=True)
    with connect() as conn, conn.cursor() as cur:
        cur.execute("SELECT table_name FROM information_schema.views "
                    "WHERE table_schema = 'mart' ORDER BY table_name")
        views = [row[0] for row in cur.fetchall()]
        for view in views:
            # explicit column list in view order
            cur.execute("SELECT column_name FROM information_schema.columns "
                        "WHERE table_schema = 'mart' AND table_name = %s "
                        "ORDER BY ordinal_position", (view,))
            columns = ", ".join(row[0] for row in cur.fetchall())
            order_by = SORT_KEYS.get(view, "1")
            target = EXPORT_DIR / f"{view}.csv"
            with target.open("wb") as handle, cur.copy(
                f"COPY (SELECT {columns} FROM mart.{view} ORDER BY {order_by}) "
                "TO STDOUT WITH (FORMAT csv, HEADER true)"
            ) as copy:
                for chunk in copy:
                    handle.write(chunk)
            cur.execute(f"SELECT count(*) FROM mart.{view}")
            print(f"  exports/{target.name:<24} {cur.fetchone()[0]:>8,} rows")


if __name__ == "__main__":
    main()
