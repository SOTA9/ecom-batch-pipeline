output "raw_landing_bucket" {
  value = google_storage_bucket.raw_landing.name
}

output "archive_bucket" {
  value = google_storage_bucket.archive.name
}

output "pipeline_artifacts_bucket" {
  value = google_storage_bucket.pipeline_artifacts.name
}

output "composer_dag_gcs_prefix" {
  value       = google_composer_environment.batch_orchestrator.config[0].dag_gcs_prefix
  description = "Upload orchestration/dags/* and dbt/* under this GCS path"
}

output "pipeline_service_account_email" {
  value = google_service_account.pipeline_sa.email
}

output "bigquery_datasets" {
  value = [
    google_bigquery_dataset.raw_ecommerce.dataset_id,
    google_bigquery_dataset.staging_ecommerce.dataset_id,
    google_bigquery_dataset.snapshots_ecommerce.dataset_id,
    google_bigquery_dataset.analytics_ecommerce.dataset_id,
    google_bigquery_dataset.marts_ecommerce.dataset_id,
    google_bigquery_dataset.seeds_ecommerce.dataset_id,
  ]
}
