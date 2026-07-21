project_name: "ecom_batch_medallion"

# One connection per environment, created in the Looker Admin > Connections
# UI (or via the Looker API/Terraform looker provider) pointing at the
# corresponding GCP project's BigQuery. Swap `connection:` in
# models/ecommerce.model.lkml per deployment, or use Looker's Git
# environment/branch-based deployment to point dev/staging users at
# "bigquery_ecommerce_dev" and prod users at "bigquery_ecommerce_prod".

constant: BQ_PROJECT_DEV {
  value: "my-gcp-project-dev"
}

constant: BQ_PROJECT_PROD {
  value: "my-gcp-project-prod"
}
