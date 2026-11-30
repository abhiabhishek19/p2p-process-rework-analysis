import csv
from collections import defaultdict
from datetime import datetime, timezone
import os
from pathlib import Path
import random
from dotenv import load_dotenv
import pg8000.native

BASE_DIR = Path(__file__).resolve().parent.parent
RAW_CSV = BASE_DIR / "data" / "raw" / "bpi_2019_raw.csv"
CLEAN_CSV = BASE_DIR / "data" / "processed" / "p2p_events_clean.csv"
STAGING_SQL = BASE_DIR / "sql" / "01_create_staging.sql"

MAX_CASES = 15_000
RANDOM_SEED = 42

CLEAN_COLUMNS = [
    "case_id",
    "po_number",
    "po_item",
    "activity",
    "event_ts",
    "vendor_id",
    "vendor_name",
    "spend_area",
    "sub_spend_area",
    "item_category",
    "item_type",
    "resource_id",
    "resource_type",
    "net_order_value",
]


def parse_utc_naive(raw_ts: str) -> datetime | None:
    """Parse an ISO timestamp string into a naive UTC datetime, or None if invalid."""
    text = (raw_ts or "").strip()
    if not text:
        return None
    try:
        dt = datetime.fromisoformat(text)
    except ValueError:
        return None
    if dt.tzinfo is not None:
        dt = dt.astimezone(timezone.utc).replace(tzinfo=None)
    return dt


def derive_resource_type(resource_id: str) -> str:
    """Classify resource_id into Batch (Automated), Human (Manual), or Unknown."""
    prefix = (resource_id or "").strip().lower()
    if prefix.startswith("batch"):
        return "Batch (Automated)"
    if prefix.startswith("user"):
        return "Human (Manual)"
    return "Unknown"


def format_numeric(raw_value: str) -> str:
    """Normalize numeric string to 2 decimals, or empty string for SQL NULL."""
    text = (raw_value or "").strip()
    if not text:
        return ""
    try:
        return f"{float(text):.2f}"
    except ValueError:
        return ""


def clean_and_sample() -> tuple[int, int, int, int]:
    """Filter 3-way match 2018-start cases, sample up to 15,000, and write clean CSV."""
    raw_rows = 0
    bad_dates = 0
    cases: dict[str, list[tuple[datetime, dict[str, str]]]] = defaultdict(list)

    with RAW_CSV.open("r", encoding="utf-8", newline="") as f:
        reader = csv.DictReader(f)
        for row in reader:
            raw_rows += 1
            item_cat = (row.get("item_category") or "").strip()
            if "3-way match" not in item_cat.lower():
                continue

            dt = parse_utc_naive(row.get("event_ts", ""))
            if dt is None:
                bad_dates += 1
                continue

            case_id = (row.get("case_id") or "").strip()
            if not case_id:
                continue

            resource_id = (row.get("resource_id") or "").strip()
            cleaned = {
                "case_id": case_id,
                "po_number": (row.get("po_number") or "").strip(),
                "po_item": (row.get("po_item") or "").strip(),
                "activity": (row.get("activity") or "").strip(),
                "event_ts": dt.strftime("%Y-%m-%d %H:%M:%S.%f"),
                "vendor_id": (row.get("vendor_id") or "").strip(),
                "vendor_name": (row.get("vendor_name") or "").strip(),
                "spend_area": (row.get("spend_area") or "").strip(),
                "sub_spend_area": (row.get("sub_spend_area") or "").strip(),
                "item_category": item_cat,
                "item_type": (row.get("item_type") or "").strip(),
                "resource_id": resource_id,
                "resource_type": derive_resource_type(resource_id),
                "net_order_value": format_numeric(row.get("net_order_value", "")),
            }
            cases[case_id].append((dt, cleaned))

    # Keep complete cases whose earliest recorded event falls in 2018.
    eligible_cases = sorted(
        cid for cid, evs in cases.items() if min(dt for dt, _ in evs).year == 2018
    )

    random.seed(RANDOM_SEED)
    sample_count = min(MAX_CASES, len(eligible_cases))
    sampled_case_ids = sorted(random.sample(eligible_cases, sample_count))

    duplicate_ts_events = 0
    CLEAN_CSV.parent.mkdir(parents=True, exist_ok=True)
    with CLEAN_CSV.open("w", encoding="utf-8", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=CLEAN_COLUMNS)
        writer.writeheader()
        for cid in sampled_case_ids:
            evs = sorted(cases[cid], key=lambda item: item[0])
            seen_ts: set[datetime] = set()
            for dt, record in evs:
                if dt in seen_ts:
                    duplicate_ts_events += 1
                else:
                    seen_ts.add(dt)
                writer.writerow(record)

    return raw_rows, bad_dates, sample_count, duplicate_ts_events


def load_to_postgres() -> tuple[int, int]:
    """Recreate stg_p2p_events, bulk-load clean CSV via COPY, and return row/case counts."""
    load_dotenv(BASE_DIR / ".env")
    conn = pg8000.native.Connection(
        user=os.environ["PG_USER"],
        password=os.environ["PG_PASSWORD"],
        host=os.environ.get("PG_HOST", "localhost"),
        port=int(os.environ.get("PG_PORT", "5432")),
        database=os.environ["PG_DB"],
    )
    try:
        ddl = STAGING_SQL.read_text(encoding="utf-8")
        for stmt in ddl.split(";"):
            stmt = stmt.strip()
            if stmt:
                conn.run(stmt)

        cols = ", ".join(CLEAN_COLUMNS)
        copy_sql = (
            f"COPY stg_p2p_events ({cols}) "
            "FROM STDIN WITH (FORMAT csv, HEADER true)"
        )
        with CLEAN_CSV.open("rb") as f:
            conn.run(copy_sql, stream=f)

        counts = conn.run(
            "SELECT COUNT(event_id), COUNT(DISTINCT case_id) FROM stg_p2p_events"
        )
        pg_rows, pg_cases = counts[0][0], counts[0][1]
        return int(pg_rows), int(pg_cases)
    finally:
        conn.close()


def main() -> None:
    raw_rows, bad_dates, sampled_cases, dup_ts_events = clean_and_sample()
    pg_rows, pg_cases = load_to_postgres()

    print(f"Raw rows read:                      {raw_rows:,}")
    print(f"Dropped bad dates (3-way match):    {bad_dates:,}")
    print(f"Sampled complete cases (2018):      {sampled_cases:,}")
    print(f"Duplicate-timestamp events in case: {dup_ts_events:,}")
    print(f"PostgreSQL stg_p2p_events rows:     {pg_rows:,}")
    print(f"PostgreSQL stg_p2p_events cases:    {pg_cases:,}")


if __name__ == "__main__":
    main()
