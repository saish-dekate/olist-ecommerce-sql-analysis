"""Validate the raw load and write docs/validation_report.md.

Runs every named query in sql/validation/raw_checks.sql against the database
and adds CSV-side counts (physical lines and parsed records) for comparison
with the loaded row counts.

Usage
  python scripts/validate_load.py
"""

from __future__ import annotations

import csv
import re
from datetime import datetime
from decimal import Decimal

from common import DOCS_DIR, RAW_DIR, SQL_DIR, TABLES, connect

CHECKS_FILE = SQL_DIR / "validation" / "raw_checks.sql"
REPORT_FILE = DOCS_DIR / "validation_report.md"
NAME_MARKER = re.compile(r"^-- name:\s*(\w+)\s*\|\s*(.+)$")
NOTE_MARKER = re.compile(r"^-- note:\s?(.*)$")


def parse_checks(text: str) -> list[dict]:
    """Split the checks file into named queries (id, title, notes, sql)."""
    checks: list[dict] = []
    for line in text.splitlines():
        name = NAME_MARKER.match(line)
        note = NOTE_MARKER.match(line)
        if name:
            checks.append({"id": name.group(1), "title": name.group(2).strip(),
                           "notes": [], "sql": []})
        elif checks and note:
            checks[-1]["notes"].append(note.group(1))
        elif checks:
            checks[-1]["sql"].append(line)
    for check in checks:
        check["sql"] = "\n".join(check["sql"]).strip()
    return checks


def csv_counts(file_name: str) -> tuple[int, int]:
    """Return (physical lines excluding header, parsed CSV records excluding header)."""
    path = RAW_DIR / file_name
    with path.open("rb") as handle:
        data = handle.read()
    physical_lines = data.count(b"\n") + (0 if data.endswith(b"\n") else 1) - 1
    with path.open(encoding="utf-8-sig", newline="") as handle:
        records = sum(1 for _ in csv.reader(handle)) - 1
    return physical_lines, records


def fmt(value) -> str:
    if value is None:
        return "NULL"
    if isinstance(value, bool):
        return "yes" if value else "no"
    if isinstance(value, int):
        return f"{value:,}"
    if isinstance(value, (float, Decimal)):
        return f"{value:,.2f}"
    return str(value).replace("|", "\\|")


def md_table(headers: list[str], rows: list[tuple]) -> str:
    numeric = [all(isinstance(r[i], (int, float, Decimal)) and not isinstance(r[i], bool)
                   for r in rows if r[i] is not None) and rows
               for i in range(len(headers))]
    align = ["---:" if is_num else "---" for is_num in numeric]
    lines = ["| " + " | ".join(headers) + " |", "| " + " | ".join(align) + " |"]
    lines += ["| " + " | ".join(fmt(v) for v in row) + " |" for row in rows]
    return "\n".join(lines)


def main() -> None:
    checks = parse_checks(CHECKS_FILE.read_text(encoding="utf-8"))
    csv_by_table = {table: csv_counts(file_name) for table, file_name, _ in TABLES}
    file_by_table = {table: file_name for table, file_name, _ in TABLES}

    sections = [
        "# Validation report: raw layer",
        "",
        f"Run at {datetime.now():%Y-%m-%d %H:%M} with `python scripts/validate_load.py`. "
        "Queries: [sql/validation/raw_checks.sql](../sql/validation/raw_checks.sql).",
    ]

    with connect() as conn, conn.cursor() as cur:
        for check in checks:
            cur.execute(check["sql"])
            headers = [col.name for col in cur.description]
            rows = cur.fetchall()

            if check["id"] == "row_counts":
                # add CSV-side counts next to the database counts
                headers = ["table_name", "csv_file", "csv_physical_lines",
                           "csv_records", "db_rows", "status"]
                rows = [(table, file_by_table[table], *csv_by_table[table], db_rows,
                         "OK" if db_rows == csv_by_table[table][1] else "MISMATCH")
                        for table, db_rows in rows]

            sections += ["", f"## {check['title']}", ""]
            if check["notes"]:
                sections += [" ".join(check["notes"]), ""]
            sections.append(md_table(headers, rows))

    REPORT_FILE.parent.mkdir(parents=True, exist_ok=True)
    REPORT_FILE.write_text("\n".join(sections) + "\n", encoding="utf-8")
    print(f"wrote {REPORT_FILE.relative_to(REPORT_FILE.parents[1])}")


if __name__ == "__main__":
    main()
