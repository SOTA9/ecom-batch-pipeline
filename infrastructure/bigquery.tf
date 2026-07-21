# BigQuery datasets one per Medallion layer, matching dbt_project.yml
# +schema config and dbt's source().

resource "google_bigquery_dataset" "raw_ecommerce" {
  dataset_id  = "raw_ecommerce"
  project     = var.project_id
  location    = var.bq_location
  description = "Bronze layer raw landing zone, append-only, audit trail"

  default_partition_expiration_ms = var.bronze_retention_days * 24 * 60 * 60 * 1000
  default_table_expiration_ms     = null # tables persist; only partitions expire
}

resource "google_bigquery_dataset" "staging_ecommerce" {
  dataset_id  = "staging_ecommerce"
  project     = var.project_id
  location    = var.bq_location
  description = "Silver layer cleaned, conformed, deduplicated (dbt staging models)"
}

resource "google_bigquery_dataset" "snapshots_ecommerce" {
  dataset_id  = "snapshots_ecommerce"
  project     = var.project_id
  location    = var.bq_location
  description = "dbt snapshot tables backing SCD Type 2 Gold dimensions"
}

resource "google_bigquery_dataset" "analytics_ecommerce" {
  dataset_id  = "analytics_ecommerce"
  project     = var.project_id
  location    = var.bq_location
  description = "Gold layer facts, dimensions, data quality log"
}

resource "google_bigquery_dataset" "marts_ecommerce" {
  dataset_id  = "marts_ecommerce"
  project     = var.project_id
  location    = var.bq_location
  description = "Gold extension pre-aggregated business marts for BI"
}

resource "google_bigquery_dataset" "seeds_ecommerce" {
  dataset_id  = "seeds_ecommerce"
  project     = var.project_id
  location    = var.bq_location
  description = "dbt seed-loaded static/reference tables"
}

# Watermark control table — idempotent incremental extraction state.
resource "google_bigquery_table" "pipeline_watermarks" {
  dataset_id = google_bigquery_dataset.raw_ecommerce.dataset_id
  table_id   = "pipeline_watermarks"
  project    = var.project_id

  deletion_protection = var.env == "prod"

  schema = jsonencode([
    { name = "table_name", type = "STRING", mode = "REQUIRED" },
    { name = "watermark_col", type = "STRING", mode = "NULLABLE" },
    { name = "last_watermark", type = "TIMESTAMP", mode = "NULLABLE" },
    { name = "last_batch_id", type = "STRING", mode = "NULLABLE" },
    { name = "last_run_at", type = "TIMESTAMP", mode = "NULLABLE" },
    { name = "rows_extracted", type = "INT64", mode = "NULLABLE" },
    { name = "status", type = "STRING", mode = "NULLABLE" },
  ])
}

# Data quality log populated by monitoring/reconciliation.py at the end
# of every Gold DAG run.
resource "google_bigquery_table" "data_quality_log" {
  dataset_id = google_bigquery_dataset.analytics_ecommerce.dataset_id
  table_id   = "data_quality_log"
  project    = var.project_id

  deletion_protection = var.env == "prod"

  time_partitioning {
    type  = "DAY"
    field = "check_run_at"
    expiration_ms = 400 * 24 * 60 * 60 * 1000  # ~13 months
  }

  clustering = ["check_name", "table_name"]

  schema = jsonencode([
    { name = "check_run_at", type = "TIMESTAMP", mode = "REQUIRED" },
    { name = "check_name", type = "STRING", mode = "REQUIRED" },
    { name = "table_name", type = "STRING", mode = "REQUIRED" },
    { name = "passed", type = "BOOL", mode = "REQUIRED" },
    { name = "total_rows", type = "INT64", mode = "NULLABLE" },
    { name = "metric_value", type = "NUMERIC", mode = "NULLABLE" },
    { name = "threshold", type = "NUMERIC", mode = "NULLABLE" },
    { name = "details", type = "STRING", mode = "NULLABLE" },
  ])
}
