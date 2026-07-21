# GCS buckets  landing zone (hot) and long-term archive.
# Lifecycle rules implement the storage-cost-optimization tiering described
# in docs/cost_optimization.md: Standard -> Coldline -> Archive -> delete.

resource "google_storage_bucket" "raw_landing" {
  name     = "${var.resource_prefix}-raw-${var.env}"
  location = var.region
  project  = var.project_id

  uniform_bucket_level_access = true
  storage_class                = "STANDARD"
  force_destroy                = var.env != "prod"

  lifecycle_rule {
    condition {
      age = var.gcs_hot_to_coldline_days
    }
    action {
      type          = "SetStorageClass"
      storage_class = "COLDLINE"
    }
  }

  lifecycle_rule {
    condition {
      age = var.gcs_coldline_to_archive_days
    }
    action {
      type          = "SetStorageClass"
      storage_class = "ARCHIVE"
    }
  }

  versioning {
    enabled = var.env == "prod"
  }
}

resource "google_storage_bucket" "archive" {
  name     = "${var.resource_prefix}-archive-${var.env}"
  location = var.region
  project  = var.project_id

  uniform_bucket_level_access = true
  storage_class                = "COLDLINE"
  force_destroy                = var.env != "prod"

  lifecycle_rule {
    condition {
      age = var.gcs_coldline_to_archive_days
    }
    action {
      type          = "SetStorageClass"
      storage_class = "ARCHIVE"
    }
  }
}

# Dedicated bucket for dbt project + Airflow DAG deployment artifacts,
# separate from data buckets for clean IAM boundaries.
resource "google_storage_bucket" "pipeline_artifacts" {
  name                         = "${var.resource_prefix}-pipeline-artifacts-${var.env}"
  location                     = var.region
  project                      = var.project_id
  uniform_bucket_level_access  = true
  storage_class                = "STANDARD"
}
