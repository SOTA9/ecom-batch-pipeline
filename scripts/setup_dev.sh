#!/usr/bin/env bash
# One-command local dev environment bootstrap.
set -euo pipefail

echo "Installing ingestion package dependencies..."
pip install -r ingestion/requirements.txt --break-system-packages 2>/dev/null || \
  pip install -r ingestion/requirements.txt

echo "Installing dbt + packages..."
pip install dbt-bigquery==1.7.* --break-system-packages 2>/dev/null || \
  pip install dbt-bigquery==1.7.*

cd dbt
dbt deps

echo ""
echo "Next steps:"
echo "  1. dbt/profiles.yml is already committed and env-var driven — nothing to copy"
echo "  2. export PIPELINE_ENV=dev GCP_PROJECT=<your-project> GOOGLE_APPLICATION_CREDENTIALS=<path-to-key>"
echo "  3. cd infrastructure && terraform init -backend-config=environments/dev.backend.hcl && terraform apply -var-file=environments/dev.tfvars"
echo "  4. bq query --use_legacy_sql=false < ../ingestion/sql/bronze_ddl.sql"
echo "  5. cd dbt && dbt seed --target dev && dbt run --target dev && dbt test --target dev"
