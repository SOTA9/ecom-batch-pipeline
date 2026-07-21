# Cloud Composer (managed Airflow) environment. Sized SMALL by default —
# batch-only orchestration (4 DAGs, ~15 tasks/run) does not need a large
# environment; right-sizing Composer is one of the biggest line items in
# a batch platform's GCP bill.

resource "google_composer_environment" "batch_orchestrator" {
  name    = "${var.resource_prefix}-composer-${var.env}"
  project = var.project_id
  region  = var.region

  config {
    software_config {
      image_version = "composer-2-airflow-2"
      env_variables = {
        PIPELINE_ENV = var.env
        GCP_PROJECT  = var.project_id
      }
      pypi_packages = {
        "dbt-bigquery" = "==1.7.*"
        "pandas"       = "==2.1.*"
        "pyarrow"      = "==14.*"
        "sqlalchemy"   = "==2.0.*"
      }
    }

    workloads_config {
      scheduler {
        cpu        = 1
        memory_gb  = 2
        storage_gb = 1
        count      = 1
      }
      web_server {
        cpu        = 0.5
        memory_gb  = 1.5
        storage_gb = 1
      }
      worker {
        cpu        = 1
        memory_gb  = 2
        storage_gb = 1
        min_count  = 1
        max_count  = 3   # autoscale for backfill days without paying for peak year-round
      }
    }

    environment_size = var.composer_environment_size

    node_config {
      service_account = google_service_account.pipeline_sa.email
    }
  }
}

resource "google_service_account" "pipeline_sa" {
  account_id   = "${var.resource_prefix}-pipeline-sa"
  display_name = "Batch pipeline service account (extraction + dbt + Composer)"
  project      = var.project_id
}

resource "google_project_iam_member" "sa_bq_data_editor" {
  project = var.project_id
  role    = "roles/bigquery.dataEditor"
  member  = "serviceAccount:${google_service_account.pipeline_sa.email}"
}

resource "google_project_iam_member" "sa_bq_job_user" {
  project = var.project_id
  role    = "roles/bigquery.jobUser"
  member  = "serviceAccount:${google_service_account.pipeline_sa.email}"
}

resource "google_project_iam_member" "sa_gcs_object_admin" {
  project = var.project_id
  role    = "roles/storage.objectAdmin"
  member  = "serviceAccount:${google_service_account.pipeline_sa.email}"
}

resource "google_project_iam_member" "sa_secret_accessor" {
  project = var.project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:${google_service_account.pipeline_sa.email}"
}
