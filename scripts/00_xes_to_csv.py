import csv
from pathlib import Path
import xml.etree.ElementTree as ET

BASE_DIR = Path(__file__).resolve().parent.parent
INPUT_XES = BASE_DIR / "data" / "raw" / "BPI_2019.xes"
OUTPUT_CSV = BASE_DIR / "data" / "raw" / "bpi_2019_raw.csv"

TRACE_ATTR_MAP = {
    "concept:name": "case_id",
    "Purchasing Document": "po_number",
    "Item": "po_item",
    "Vendor": "vendor_id",
    "Name": "vendor_name",
    "Spend area text": "spend_area",
    "Sub spend area text": "sub_spend_area",
    "Item Category": "item_category",
    "Item Type": "item_type",
    "Document Type": "doc_type",
    "Company": "company",
}

EVENT_ATTR_MAP = {
    "concept:name": "activity",
    "time:timestamp": "event_ts",
    "org:resource": "resource_id",
    "Cumulative net worth (EUR)": "net_order_value",
}

FIELDNAMES = list(TRACE_ATTR_MAP.values()) + list(EVENT_ATTR_MAP.values())


def convert_xes_to_csv(input_path: Path, output_path: Path) -> None:
    """Stream XES traces and events into a flat CSV without loading the XML tree."""
    output_path.parent.mkdir(parents=True, exist_ok=True)

    trace_attrs: dict[str, str] = {}
    event_attrs: dict[str, str] = {}
    in_trace = False
    in_event = False
    event_count = 0

    with output_path.open("w", encoding="utf-8", newline="") as csv_file:
        writer = csv.DictWriter(csv_file, fieldnames=FIELDNAMES, restval="")
        writer.writeheader()

        for action, elem in ET.iterparse(input_path, events=("start", "end")):
            tag = elem.tag.rsplit("}", 1)[-1]

            if action == "start":
                if tag == "trace":
                    trace_attrs = {}
                    in_trace = True
                    in_event = False
                elif tag == "event":
                    event_attrs = {}
                    in_event = True
                continue

            if tag == "event":
                writer.writerow({**trace_attrs, **event_attrs})
                event_count += 1
                if event_count % 250_000 == 0:
                    print(f"Processed {event_count:,} events...")
                in_event = False
                elem.clear()
            elif tag == "trace":
                in_trace = False
                elem.clear()
            elif "key" in elem.attrib:
                # Ignore <global> defaults outside <trace>; trace attributes precede <event> in BPI 2019.
                key = elem.attrib["key"]
                value = elem.attrib.get("value", "")
                if in_event and key in EVENT_ATTR_MAP:
                    event_attrs[EVENT_ATTR_MAP[key]] = value
                elif in_trace and not in_event and key in TRACE_ATTR_MAP:
                    trace_attrs[TRACE_ATTR_MAP[key]] = value

    print(f"Completed: {event_count:,} events written to {output_path}")


if __name__ == "__main__":
    convert_xes_to_csv(INPUT_XES, OUTPUT_CSV)
