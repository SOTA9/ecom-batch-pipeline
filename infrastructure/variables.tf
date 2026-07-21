variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "region" {
  description = "Primary GCP region"
  type        = string
  default     = "us-central1"
}

variable "bq_location" {
  description = "BigQuery dataset location (multi-region recommended for cost/availability)"
  type        = string
  default     = "US"
}

variable "env" {
  description = "Environment name: dev | staging | prod"
  type        = string
}

variable "resource_prefix" {
  description = "Prefix applied to all bucket/dataset names"
  type        = string
  default     = "ecom"
}

variable "bronze_retention_days" {
  description = "Days before Bronze BQ partitions expire (hot storage cost control)"
  type        = number
  default     = 90
}

variable "gcs_hot_to_coldline_days" {
  description = "Days before GCS objects auto-transition Standard -> Coldline"
  type        = number
  default     = 90
}

variable "gcs_coldline_to_archive_days" {
  description = "Days before GCS objects auto-transition Coldline -> Archive"
  type        = number
  default     = 365
}

variable "composer_environment_size" {
  description = "Composer environment size: ENVIRONMENT_SIZE_SMALL|MEDIUM|LARGE"
  type        = string
  default     = "ENVIRONMENT_SIZE_SMALL"
}

variable "alert_slack_webhook_secret" {
  description = "Secret Manager secret name holding the Slack webhook URL"
  type        = string
  default     = "slack-data-alerts-webhook"
}
