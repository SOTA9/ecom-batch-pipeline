-- Every Gold DAG run appends one row per check here

CREATE TABLE IF NOT EXISTS analytics_ecommerce.data_quality_log (
    check_run_at        TIMESTAMP NOT NULL,
    check_name          STRING NOT NULL,
    table_name          STRING NOT NULL,
    passed              BOOL NOT NULL,
    total_rows          INT64,
    metric_value         NUMERIC,       -- generic slot: orphan %, revenue diff, row diff, etc.
    threshold            NUMERIC,
    details             STRING
)
PARTITION BY DATE(check_run_at)
CLUSTER BY check_name, table_name
OPTIONS (partition_expiration_days = 400);   -- keep ~13 months of DQ history for trend analysis
