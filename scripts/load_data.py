"""Build the database: load the nine Olist CSV files, then the clean layer
and the dashboard marts.

Steps
  1. Check that every CSV exists and that its header matches the expected
     columns (stops before touching the database if not).
  2. Rebuild schema "raw" from sql/00_schema.sql.
  3. Bulk-load each file with COPY ... (FORMAT csv). PostgreSQL's CSV parser
     handles quoted fields, so line breaks and quotes inside review comments
     load correctly.
  4. Build schema "clean" (sql/01_clean_views.sql) and schema "mart"
     (sql/02_dashboard_marts.sql).

Everything runs in a single transaction: the build either completes fully
or leaves the database unchanged.

Usage
  python scripts/load_data.py
"""

from __future__ import annotations

import csv
import sys
import time
from pathlib import Path

from common import RAW_DIR, ROOT, SQL_DIR, TABLES, connect

CHUNK_BYTES = 1 << 20  # stream files to COPY in 1 MB chunks
LAYER_FILES = ["01_clean_views.sql", "02_dashboard_marts.sql"]  # run after the load


def check_files() -> None:
    """Fail fast if a CSV is missing or its header is not what we expect."""
    problems = []
    for table, file_name, columns in TABLES:
        path = RAW_DIR / file_name
        if not path.exists():
            problems.append(f"missing file: {path.relative_to(ROOT)}")
            continue
        with path.open(encoding="utf-8-sig", newline="") as handle:
            header = next(csv.reader(handle))
        if header != columns:
            problems.append(f"{file_name}: header {header} != expected {columns}")
    if problems:
        sys.exit("Input check failed:\n  " + "\n  ".join(problems))


def run_sql_file(cur, path: Path) -> None:
    print(f"running {path.relative_to(ROOT)}")
    cur.execute(path.read_text(encoding="utf-8"))


def copy_table(cur, table: str, file_name: str, columns: list[str]) -> int:
    column_list = ", ".join(columns)
    copy_sql = (f"COPY raw.{table} ({column_list}) "
                "FROM STDIN WITH (FORMAT csv, HEADER true)")
    with cur.copy(copy_sql) as copy, (RAW_DIR / file_name).open("rb") as handle:
        while chunk := handle.read(CHUNK_BYTES):
            copy.write(chunk)
    cur.execute(f"SELECT count(*) FROM raw.{table}")
    return cur.fetchone()[0]


def main() -> None:
    check_files()
    started = time.perf_counter()

    with connect() as conn, conn.cursor() as cur:
        run_sql_file(cur, SQL_DIR / "00_schema.sql")
        for table, file_name, columns in TABLES:
            rows = copy_table(cur, table, file_name, columns)
            print(f"  loaded raw.{table:<36} {rows:>10,} rows")
        for file_name in LAYER_FILES:
            if (SQL_DIR / file_name).exists():
                run_sql_file(cur, SQL_DIR / file_name)
        cur.execute("ANALYZE")
        # leaving the "with connect()" block commits the transaction

    print(f"done in {time.perf_counter() - started:.1f}s")


if __name__ == "__main__":
    main()
