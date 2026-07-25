# Provisions the Secret Manager secret CONTAINER referenced by
# ingestion/config/tables.yml and ingestion/run_extraction.py. Terraform
# creates the secret and grants the pipeline service account read access;
# it deliberately does NOT set the secret VALUE (the actual connection
# string) — that is injected out-of-band by whoever owns the source
# credentials, via (example for prod):
#
#   echo -n "postgresql://readonly_user:PASSWORD@HOST:5432/DBNAME" | \
#     gcloud secrets versions add ecom-pg-conn-prod --data-file=- --project=my-gcp-project-prod
#
# and for dev:
#
#   echo -n "postgresql://readonly_user:PASSWORD@HOST:5432/DBNAME" | \
#     gcloud secrets versions add ecom-pg-conn-dev --data-file=- --project=my-gcp-project-dev
#
# Never put real credentials in a .tfvars file or in version control.
#
# NOTE: the previous version hardcoded "prod-pg-conn" as the secret_id in
# every environment (dev included), unlike every other resource in this
# repo (buckets, datasets, Slack webhook secret) which is correctly
# env-scoped via var.env. Left as-is, the dev deployment would provision
# and read a secret literally named "prod-pg-conn" — confusing at best,
# and a real risk if that name is ever copy-pasted into a shared secret
# store. Now scoped consistently below.

resource "google_secret_manager_secret" "source_pg_conn" {
  secret_id = "${var.resource_prefix}-pg-conn-${var.env}"
  project   = var.project_id

  replication {
    auto {}
  }
}

# A placeholder first version so the secret is queryable immediately after
# `terraform apply` (extraction will fail auth against the real DB until
# the real value is added via `gcloud secrets versions add`, which is the
# intended manual step — see docs/deployment_guide.md "Secrets" section).
resource "google_secret_manager_secret_version" "source_pg_conn_placeholder" {
  secret      = google_secret_manager_secret.source_pg_conn.id
  secret_data = "REPLACE_ME_VIA_GCLOUD_SECRETS_VERSIONS_ADD"

  lifecycle {
    ignore_changes = [secret_data]  # don't let terraform ever overwrite the real value
  }
}

resource "google_secret_manager_secret_iam_member" "pipeline_sa_secret_access" {
  secret_id = google_secret_manager_secret.source_pg_conn.id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.pipeline_sa.email}"
  project   = var.project_id
}
