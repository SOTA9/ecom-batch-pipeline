#!/usr/bin/env bash
# scripts/bootstrap_gcp.sh
# =========================
# ONE-TIME, PER-ENVIRONMENT bootstrap. Run this manually, once, by a human
# with project-owner rights, BEFORE the first `terraform apply` and BEFORE
# the first CI pipeline run. Terraform cannot create the bucket that holds
# its own state, and CI cannot authenticate to GCP before a deploy service
# account + key exist — this script closes exactly that chicken-and-egg
# gap and nothing else. Everything after this point is handled by
# Terraform + GitLab CI.
#
# Usage:
#   ./scripts/bootstrap_gcp.sh dev my-gcp-project-dev us-central1
#   ./scripts/bootstrap_gcp.sh prod my-gcp-project-prod us-central1
#
# Prerequisites: gcloud CLI authenticated as a user with
# roles/owner or equivalent (resourcemanager, iam, serviceusage admin) on
# the target project.
set -euo pipefail

ENV="${1:?Usage: bootstrap_gcp.sh <env> <project_id> <region>}"
PROJECT_ID="${2:?Usage: bootstrap_gcp.sh <env> <project_id> <region>}"
REGION="${3:-us-central1}"
RESOURCE_PREFIX="ecom"

SA_NAME="${RESOURCE_PREFIX}-cicd-deploy-${ENV}"
SA_EMAIL="${SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"
TF_STATE_BUCKET="${RESOURCE_PREFIX}-tfstate-${ENV}-${PROJECT_ID}"
KEY_OUTPUT_PATH="./${SA_NAME}-key.json"

echo "=============================================================="
echo " Bootstrapping GCP project: ${PROJECT_ID}  (env=${ENV})"
echo "=============================================================="

echo "--> Setting active project"
gcloud config set project "${PROJECT_ID}"

echo "--> Enabling required APIs (idempotent — safe to re-run)"
gcloud services enable \
  bigquery.googleapis.com \
  storage.googleapis.com \
  composer.googleapis.com \
  secretmanager.googleapis.com \
  cloudresourcemanager.googleapis.com \
  iam.googleapis.com \
  sqladmin.googleapis.com \
  cloudbuild.googleapis.com \
  --project "${PROJECT_ID}"

echo "--> Creating Terraform remote-state bucket (idempotent)"
if ! gsutil ls -b "gs://${TF_STATE_BUCKET}" >/dev/null 2>&1; then
  gsutil mb -p "${PROJECT_ID}" -l "${REGION}" "gs://${TF_STATE_BUCKET}"
  gsutil versioning set on "gs://${TF_STATE_BUCKET}"   # protects state from accidental overwrite/corruption
else
  echo "    Bucket gs://${TF_STATE_BUCKET} already exists — skipping create"
fi

echo "--> Creating CI/CD deploy service account (idempotent)"
if ! gcloud iam service-accounts describe "${SA_EMAIL}" >/dev/null 2>&1; then
  gcloud iam service-accounts create "${SA_NAME}" \
    --display-name "CI/CD deploy identity for ${ENV} (Terraform + dbt + DAG sync)"
else
  echo "    Service account ${SA_EMAIL} already exists — skipping create"
fi

echo "--> Granting IAM roles needed to run Terraform + dbt + gsutil sync"
# Scoped to what CI actually needs to do: manage the resources this
# project provisions, run BQ jobs/dbt, read/write GCS, manage Composer,
# and (for the initial run only) act as a resource-manager admin so
# Terraform can create datasets/buckets/service-accounts on first apply.
for ROLE in \
  roles/bigquery.admin \
  roles/storage.admin \
  roles/composer.admin \
  roles/secretmanager.admin \
  roles/iam.serviceAccountAdmin \
  roles/iam.serviceAccountUser \
  roles/resourcemanager.projectIamAdmin
do
  gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
    --member="serviceAccount:${SA_EMAIL}" \
    --role="${ROLE}" \
    --condition=None \
    --quiet > /dev/null
done

echo "--> Generating a deploy key for ${SA_EMAIL}"
echo "    ⚠️  Store this in your CI/CD system's MASKED, PROTECTED variable"
echo "    (e.g. GitLab: Settings -> CI/CD -> Variables -> GCP_SA_KEY_${ENV^^})"
echo "    then DELETE the local file. Never commit this key."
gcloud iam service-accounts keys create "${KEY_OUTPUT_PATH}" \
  --iam-account "${SA_EMAIL}"

echo "--> Creating placeholder Secret Manager secrets (empty — fill in manually)"
for SECRET in "prod-pg-conn" "slack-data-alerts-webhook"; do
  if ! gcloud secrets describe "${SECRET}" --project "${PROJECT_ID}" >/dev/null 2>&1; then
    echo -n "REPLACE_ME" | gcloud secrets create "${SECRET}" \
      --project "${PROJECT_ID}" \
      --replication-policy="automatic" \
      --data-file=-
    echo "    Created placeholder secret '${SECRET}' — populate the real value with:"
    echo "      echo -n '<real-value>' | gcloud secrets versions add ${SECRET} --project ${PROJECT_ID} --data-file=-"
  else
    echo "    Secret ${SECRET} already exists — skipping create"
  fi
done

cat <<EOF

==============================================================
Bootstrap complete for ${ENV} (${PROJECT_ID})

Manual steps still required before the first pipeline run:
  1. Fill in the real source DB connection string:
     echo -n '<postgresql+psycopg2://...>' | \\
       gcloud secrets versions add prod-pg-conn --project ${PROJECT_ID} --data-file=-
  2. Fill in the real Slack webhook URL:
     echo -n '<https://hooks.slack.com/...>' | \\
       gcloud secrets versions add slack-data-alerts-webhook --project ${PROJECT_ID} --data-file=-
  3. Upload the contents of ${KEY_OUTPUT_PATH} to your CI system as a
     masked/protected variable (GCP_SA_KEY_${ENV^^}), then:
        rm ${KEY_OUTPUT_PATH}
  4. Fill in infrastructure/environments/${ENV}.backend.hcl with bucket:
        "${TF_STATE_BUCKET}"
  5. Fill in infrastructure/environments/${ENV}.tfvars with project_id:
        "${PROJECT_ID}"
  6. Run the FIRST terraform apply from a trusted local machine (dev only):
        make tf-apply ENV=${ENV}
     For prod, the first apply should still go through the tagged,
     approval-gated pipeline (see docs/deployment_guide.md) — this
     bootstrap script only creates what Terraform itself cannot.
==============================================================
EOF
