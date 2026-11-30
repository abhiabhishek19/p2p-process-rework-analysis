DROP TABLE IF EXISTS stg_p2p_events;

CREATE TABLE stg_p2p_events (
    event_id        BIGSERIAL PRIMARY KEY,
    case_id         TEXT NOT NULL,
    po_number       TEXT,
    po_item         TEXT,
    activity        TEXT NOT NULL,
    event_ts        TIMESTAMP NOT NULL,
    vendor_id       TEXT,
    vendor_name     TEXT,
    spend_area      TEXT,
    sub_spend_area  TEXT,
    item_category   TEXT,
    item_type       TEXT,
    resource_id     TEXT,
    resource_type   TEXT,
    net_order_value NUMERIC(14, 2)
);

CREATE INDEX idx_stg_p2p_events_case_ts
    ON stg_p2p_events (case_id, event_ts);
