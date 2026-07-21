# Apply with: terraform apply -var-file=environments/prod.tfvars
# NEVER apply this file without going through the CI/CD approval gate
# (see ci/deploy-prod.gitlab-ci.yml) — no local `terraform apply` against prod.

project_id                  = "my-gcp-project-prod"
region                       = "us-central1"
bq_location                  = "US"
env                          = "prod"
resource_prefix              = "ecom"

bronze_retention_days        = 90
gcs_hot_to_coldline_days     = 90
gcs_coldline_to_archive_days = 365
composer_environment_size    = "ENVIRONMENT_SIZE_SMALL"   # bump to MEDIUM if scheduler lag appears in metrics
alert_slack_webhook_secret   = "slack-data-alerts-webhook-prod"
