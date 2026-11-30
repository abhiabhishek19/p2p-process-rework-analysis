# SAP Procure-to-Pay (P2P) Process Mining & Rework Analytics

An end-to-end ELT, Star Schema data warehouse, and Power BI process mining solution analyzing **15,000 SAP Purchase Order items** (**97,954 event log records** across **36 SAP activities**) from the **BPI Challenge 2019** dataset to quantify process rework, payment block bottlenecks, cycle-time variance, and manual vs. batch automation rates.

---

## Executive Findings & Validated Benchmarks

| KPI Metric | Validated Value | Operational & SAP ERP Insight |
| :--- | :---: | :--- |
| **Total PO Items Analyzed** | **15,000** | Complete 2018 3-way match purchase order line items (`11,694` invoice-cleared; `3,306` open) |
| **First-Time-Right (FTR) %** | **63.0%** | Completed POs cleared via `F110`/`F-53` with zero `ME22N` amendments or `MRBR` blocks |
| **Rework Rate %** | **15.5%** | POs requiring post-creation amendments (`Change Quantity`, `Change Price`, `Change Approval`) |
| **Payment Block Rate %** | **24.1%** | POs triggering FI payment holds (`Set/Remove Payment Block` via `MRBR` / `FB02`) |
| **Maverick PO Rate %** | **0.0%** | SAP `MIRO` strictly enforces PO-before-Invoice-Receipt 3-way match validation |
| **Median Cycle Time** | **78.0 Days** | End-to-end PO creation to FI invoice clearing (`Clear Invoice`) |
| **P90 Cycle Time** | **127.7 Days** | +49.7-day tail latency driven by price/quantity loops and payment block holds |

---

## Architecture & Tech Stack

```text
BPI_2019.xes (1.59M raw events)
       │
       ▼  Python stdlib (xml.etree.ElementTree.iterparse + csv)
bpi_2019_raw.csv ──► 01_clean_and_load.py (pg8000 COPY bulk load)
                           │
                           ▼
             PostgreSQL (p2p_analytics)
             ├── stg_p2p_events (97,954 staged events)
             └── Star Schema Warehouse
                 ├── fact_po_summary (15,000 cases)
                 ├── fact_po_events  (97,954 transitions + LEAD wait times)
                 ├── dim_sap_activity_map (36 SAP T-Codes & sort_priority)
                 ├── dim_vendor
                 └── dim_date
                           │
                           ▼  Import Mode + DAX Semantic Layer
             Power BI Desktop (3-Page Interactive Report)
