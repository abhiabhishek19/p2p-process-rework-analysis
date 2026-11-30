-- 1. Expect 0: Every staging event matched the SAP mapping table
SELECT COUNT(*) AS unmapped_events
FROM stg_p2p_events e
LEFT JOIN dim_sap_activity_map m ON e.activity = m.activity
WHERE m.activity IS NULL;

-- 2. Expect 0: No negative cycle durations
SELECT COUNT(*) AS negative_cycle_cases
FROM fact_po_summary
WHERE total_cycle_days < 0;

-- 3. Expect 0: Referential integrity across Star Schema dimensions
SELECT
    (SELECT COUNT(*) FROM fact_po_summary f LEFT JOIN dim_vendor v ON f.vendor_id = v.vendor_id WHERE v.vendor_id IS NULL) AS orphan_vendors,
    (SELECT COUNT(*) FROM fact_po_summary f LEFT JOIN dim_date d   ON f.po_created_date = d.date_key WHERE d.date_key IS NULL) AS orphan_dates;

-- 4. Baseline KPI Benchmark (Record these exact numbers to verify Power BI!)
SELECT
    COUNT(*) AS total_cases,
    SUM(is_completed) AS completed_cases,
    ROUND(100.0 * AVG(CASE WHEN is_completed = 1 THEN is_happy_path END), 1) AS ftr_pct_completed,
    ROUND(100.0 * AVG(has_rework), 1) AS rework_rate_pct,
    ROUND(100.0 * AVG(has_payment_block), 1) AS payment_block_pct,
    ROUND(100.0 * AVG(is_maverick_po), 1) AS maverick_po_pct,
    ROUND(PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY total_cycle_days) FILTER (WHERE is_completed = 1)::numeric, 1) AS median_cycle_days,
    ROUND(PERCENTILE_CONT(0.90) WITHIN GROUP (ORDER BY total_cycle_days) FILTER (WHERE is_completed = 1)::numeric, 1) AS p90_cycle_days
FROM fact_po_summary;