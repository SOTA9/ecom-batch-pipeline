# Apply with: terraform apply -var-file=environments/dev.tfvars

project_id                  = "my-gcp-project-dev"
region                       = "us-central1"
bq_location                  = "US"
env                          = "dev"
resource_prefix              = "ecom"

# Cheaper/faster settings appropriate for a dev sandbox that gets torn down
# and rebuilt often.
bronze_retention_days        = 14
gcs_hot_to_coldline_days     = 30
gcs_coldline_to_archive_days = 90
composer_environment_size    = "ENVIRONMENT_SIZE_SMALL"
alert_slack_webhook_secret   = "slack-data-alerts-webhook-dev"
