-- =============================================================================
-- 1. DIM_SAP_ACTIVITY_MAP (SAP ERP Domain Translation & Tie-Breaker Layer)
-- =============================================================================
DROP TABLE IF EXISTS dim_sap_activity_map CASCADE;

CREATE TABLE dim_sap_activity_map (
    activity          VARCHAR(128) PRIMARY KEY,
    sap_module        VARCHAR(16)  NOT NULL,
    sap_tcode         VARCHAR(32)  NOT NULL,
    sap_source_table  VARCHAR(64)  NOT NULL,
    activity_group    VARCHAR(32)  NOT NULL,
    sort_priority     INT          NOT NULL
);

INSERT INTO dim_sap_activity_map
    (activity, sap_module, sap_tcode, sap_source_table, activity_group, sort_priority)
VALUES
    -- Pre-PO & SAP SRM Shopping Cart Stage
    ('SRM: Created',                        'SRM',   'BBP_SC',       'CRMD_ORDERADM_H',  'Pre-PO / SRM',     5),
    ('SRM: Awaiting Approval',              'SRM',   'BBP_SC',       'SWWWIHEAD',        'Pre-PO / SRM',     6),
    ('SRM: Document Completed',             'SRM',   'BBP_SC',       'CRMD_ORDERADM_H',  'Pre-PO / SRM',     7),
    ('SRM: Complete',                       'SRM',   'BBP_SC',       'CRMD_ORDERADM_H',  'Pre-PO / SRM',     8),
    ('SRM: Ordered',                        'SRM',   'BBP_SC',       'CRMD_ORDERADM_H',  'Pre-PO / SRM',     9),
    ('SRM: Change was Transmitted',         'SRM',   'BBP_SC',       'BBP_PDHGP',        'Rework',          10),
    ('SRM: In Transfer to Execution Syst.', 'SRM',   'BBP_SC',       'BBP_PDHGP',        'Pre-PO / SRM',    11),
    ('SRM: Transfer Failed (E.Sys.)',       'SRM',   'RZ20 / BBP',   'BBP_PDHGP',        'Compliance Block',12),
    ('SRM: Deleted',                        'SRM',   'BBP_SC',       'CRMD_ORDERADM_H',  'Cancellation',    13),
    ('Create Purchase Requisition Item',    'MM',    'ME51N',        'EBAN',             'Pre-PO / SRM',    15),
    ('Release Purchase Requisition',        'MM',    'ME54N',        'EBAN',             'Pre-PO / SRM',    16),

    -- Purchase Order Creation & Confirmation (MM)
    ('Create Purchase Order Item',          'MM',    'ME21N',        'EKKO / EKPO',      'Standard',        20),
    ('Release Purchase Order',              'MM',    'ME29N',        'EKKO',             'Standard',        22),
    ('Receive Order Confirmation',          'MM',    'ME22N / IDoc', 'EKES',             'Standard',        25),
    ('Update Order Confirmation',           'MM',    'ME22N / IDoc', 'EKES',             'Rework',          26),

    -- PO Amendments & Rework Loops (MM Change Logs)
    ('Change Price',                        'MM',    'ME22N',        'CDHDR / CDPOS',    'Rework',          30),
    ('Change Quantity',                     'MM',    'ME22N',        'CDHDR / CDPOS',    'Rework',          31),
    ('Change Approval for Purchase Order',  'MM',    'ME22N / ME29N','CDHDR / CDPOS',    'Rework',          32),
    ('Change Delivery Indicator',           'MM',    'ME22N',        'CDHDR / CDPOS',    'Rework',          33),
    ('Change Storage Location',             'MM',    'ME22N',        'CDHDR / CDPOS',    'Rework',          34),
    ('Change Currency',                     'MM',    'ME22N',        'CDHDR / CDPOS',    'Rework',          35),
    ('Block Purchase Order Item',           'MM',    'ME22N',        'EKPO',             'Compliance Block',36),
    ('Reactivate Purchase Order Item',      'MM',    'ME22N',        'EKPO',             'Rework',          37),
    ('Delete Purchase Order Item',          'MM',    'ME22N',        'EKPO',             'Cancellation',    38),

    -- Goods Receipt & Service Entry (MM)
    ('Record Goods Receipt',                'MM',    'MIGO',         'MATDOC / EKBE',    'Standard',        40),
    ('Record Service Entry Sheet',          'MM',    'ML81N',        'ESSR / EKBE',      'Standard',        41),
    ('Cancel Goods Receipt',                'MM',    'MIGO / MBST',  'MATDOC / EKBE',    'Rework',          45),

    -- Invoice Verification & FI Clearing (MM/FI & FI)
    ('Vendor creates invoice',              'MM/FI', 'EDI / Portal', 'RBKP',             'Standard',        50),
    ('Vendor creates debit memo',           'MM/FI', 'EDI / Portal', 'RBKP',             'Rework',          51),
    ('Record Invoice Receipt',              'MM/FI', 'MIRO',         'RBKP / RSEG',      'Standard',        55),
    ('Record Subsequent Invoice',           'MM/FI', 'MIRO',         'RBKP / RSEG',      'Rework',          56),
    ('Cancel Invoice Receipt',              'MM/FI', 'MR8M',         'RBKP / BKPF',      'Rework',          58),
    ('Cancel Subsequent Invoice',           'MM/FI', 'MR8M',         'RBKP / BKPF',      'Rework',          59),
    ('Set Payment Block',                   'FI',    'FB02 / MIRO',  'BSEG / RBKP',      'Compliance Block',65),
    ('Remove Payment Block',                'FI',    'MRBR / FB02',  'BSEG / RBKP',      'Compliance Block',70),
    ('Clear Invoice',                       'FI',    'F110 / F-53',  'BKPF / BSEG',      'Standard',        90);


-- =============================================================================
-- 2. DIM_VENDOR (Supplier Master Dimension)
-- =============================================================================
DROP TABLE IF EXISTS dim_vendor CASCADE;

CREATE TABLE dim_vendor AS
SELECT
    COALESCE(NULLIF(TRIM(vendor_id), ''), 'UNKNOWN') AS vendor_id,
    MAX(COALESCE(NULLIF(TRIM(vendor_name), ''), 'Unknown Vendor')) AS vendor_name,
    MODE() WITHIN GROUP (ORDER BY COALESCE(NULLIF(TRIM(spend_area), ''), 'Unclassified')) AS primary_spend_area
FROM stg_p2p_events
GROUP BY COALESCE(NULLIF(TRIM(vendor_id), ''), 'UNKNOWN');

ALTER TABLE dim_vendor ADD PRIMARY KEY (vendor_id);


-- =============================================================================
-- 3. DIM_DATE (Calendar Dimension for Power BI Time Intelligence)
-- =============================================================================
DROP TABLE IF EXISTS dim_date CASCADE;

CREATE TABLE dim_date AS
WITH bounds AS (
    SELECT MIN(event_ts)::date AS min_dt, MAX(event_ts)::date AS max_dt
    FROM stg_p2p_events
)
SELECT
    d::date AS date_key,
    EXTRACT(YEAR FROM d)::int AS year_num,
    EXTRACT(QUARTER FROM d)::int AS quarter_num,
    'Q' || EXTRACT(QUARTER FROM d)::text AS quarter_label,
    EXTRACT(MONTH FROM d)::int AS month_num,
    TO_CHAR(d, 'Mon') AS month_short,
    TO_CHAR(d, 'YYYY-MM') AS year_month
FROM bounds, generate_series(bounds.min_dt, bounds.max_dt, interval '1 day') AS d;

ALTER TABLE dim_date ADD PRIMARY KEY (date_key);


-- =============================================================================
-- 4. FACT_PO_EVENTS (Transition-Level Event Fact Table)
-- =============================================================================
DROP TABLE IF EXISTS fact_po_events CASCADE;

CREATE TABLE fact_po_events AS
WITH ordered_events AS (
    SELECT
        e.event_id,
        e.case_id,
        e.activity,
        e.event_ts,
        e.resource_type,
        m.sap_module,
        m.sap_tcode,
        m.activity_group,
        ROW_NUMBER() OVER (
            PARTITION BY e.case_id
            ORDER BY e.event_ts ASC, m.sort_priority ASC, e.event_id ASC
        ) AS step_seq
    FROM stg_p2p_events e
    JOIN dim_sap_activity_map m ON e.activity = m.activity
)
SELECT
    event_id,
    case_id,
    step_seq,
    activity,
    event_ts,
    resource_type,
    sap_module,
    sap_tcode,
    activity_group,
    LEAD(activity) OVER (PARTITION BY case_id ORDER BY step_seq) AS next_activity,
    LEAD(event_ts) OVER (PARTITION BY case_id ORDER BY step_seq) AS next_event_ts,
    ROUND(
        EXTRACT(EPOCH FROM (
            LEAD(event_ts) OVER (PARTITION BY case_id ORDER BY step_seq) - event_ts
        )) / 3600.0, 2
    ) AS hours_to_next_step,
    CASE WHEN activity_group = 'Rework' THEN 1 ELSE 0 END AS is_rework_event,
    CASE WHEN activity_group = 'Compliance Block' THEN 1 ELSE 0 END AS is_block_event
FROM ordered_events;

ALTER TABLE fact_po_events ADD PRIMARY KEY (event_id);
CREATE INDEX idx_fact_events_case ON fact_po_events (case_id);
CREATE INDEX idx_fact_events_act  ON fact_po_events (activity);


-- =============================================================================
-- 5. FACT_PO_SUMMARY (Case-Level Fact Table: 1 Row per Purchase Order Item)
-- =============================================================================
DROP TABLE IF EXISTS fact_po_summary CASCADE;

CREATE TABLE fact_po_summary AS
WITH case_meta AS (
    SELECT
        case_id,
        MAX(po_number) AS po_number,
        MAX(COALESCE(NULLIF(TRIM(vendor_id), ''), 'UNKNOWN')) AS vendor_id,
        MAX(COALESCE(NULLIF(TRIM(spend_area), ''), 'Unclassified')) AS spend_area,
        MAX(COALESCE(NULLIF(TRIM(sub_spend_area), ''), 'Unclassified')) AS sub_spend_area,
        MAX(item_category) AS item_category,
        MAX(item_type) AS item_type,
        MAX(net_order_value) AS net_order_value
    FROM stg_p2p_events
    GROUP BY case_id
),
case_metrics AS (
    SELECT
        case_id,
        MIN(event_ts)::date AS po_created_date,
        MIN(event_ts) AS first_event_ts,
        MAX(event_ts) AS last_event_ts,
        MIN(CASE WHEN activity = 'Create Purchase Order Item' THEN event_ts END) AS po_create_ts,
        MIN(CASE WHEN activity = 'Record Invoice Receipt' THEN event_ts END) AS first_ir_ts,
        MAX(CASE WHEN activity = 'Clear Invoice' THEN event_ts END) AS clear_inv_ts,
        COUNT(*) AS total_events,
        SUM(is_rework_event) AS rework_touch_count,
        SUM(is_block_event) AS block_count,
        SUM(CASE WHEN resource_type = 'Human (Manual)' THEN 1 ELSE 0 END) AS manual_event_count,
        STRING_AGG(activity, ' -> ' ORDER BY step_seq) AS process_variant
    FROM fact_po_events
    GROUP BY case_id
)
SELECT
    m.case_id,
    m.po_number,
    m.vendor_id,
    m.spend_area,
    m.sub_spend_area,
    m.item_category,
    m.item_type,
    m.net_order_value,
    c.po_created_date,
    c.total_events,
    c.rework_touch_count,
    c.block_count,
    c.manual_event_count,
    ROUND(c.manual_event_count::numeric / NULLIF(c.total_events, 0), 4) AS manual_touch_ratio,
    CASE WHEN c.clear_inv_ts IS NOT NULL THEN 1 ELSE 0 END AS is_completed,
    ROUND(
        EXTRACT(EPOCH FROM (COALESCE(c.clear_inv_ts, c.last_event_ts) - c.first_event_ts)) / 86400.0, 2
    ) AS total_cycle_days,
    CASE WHEN c.rework_touch_count > 0 THEN 1 ELSE 0 END AS has_rework,
    CASE WHEN c.block_count > 0 THEN 1 ELSE 0 END AS has_payment_block,
    CASE
        WHEN c.first_ir_ts IS NOT NULL
             AND c.po_create_ts IS NOT NULL
             AND c.first_ir_ts < c.po_create_ts THEN 1
        ELSE 0
    END AS is_maverick_po,
    CASE
        WHEN c.clear_inv_ts IS NOT NULL
             AND c.rework_touch_count = 0
             AND c.block_count = 0
             AND NOT (c.first_ir_ts IS NOT NULL AND c.po_create_ts IS NOT NULL AND c.first_ir_ts < c.po_create_ts)
        THEN 1
        ELSE 0
    END AS is_happy_path,
    c.process_variant
FROM case_meta m
JOIN case_metrics c ON m.case_id = c.case_id;

ALTER TABLE fact_po_summary ADD PRIMARY KEY (case_id);
CREATE INDEX idx_fact_sum_date   ON fact_po_summary (po_created_date);
CREATE INDEX idx_fact_sum_vendor ON fact_po_summary (vendor_id);