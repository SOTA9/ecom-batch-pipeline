#!/usr/bin/env bash
# Syncs the looker/ subfolder of THIS monorepo into the standalone git repo
# that a Looker project is actually Git-connected to.
#
# WHY A SEPARATE REPO: Looker's native Git integration connects a LookML
# project to the ROOT of a repository — it cannot track a subdirectory of
# a larger monorepo. Since looker/ lives inside ecom-batch-pipeline here,
# CI mirrors it out to its own repo on every relevant deploy, and that
# target repo is what Looker's project settings actually point to.
#
# One-time manual setup (do this once per environment, analogous to
# scripts/bootstrap_gcp.sh being the one manual infra step):
#   1. Create an empty repo, e.g. ecom-analytics-looker-dev / -prod.
#   2. In Looker Admin > Projects > ecom_batch_medallion_{env} > Git
#      Repository, connect it to that repo (deploy key or HTTPS + PAT).
#   3. Add these as masked/protected CI/CD variables in GitLab:
#        LOOKER_GIT_URL_DEV / LOOKER_GIT_URL_PROD    (https clone URL)
#        LOOKER_GIT_TOKEN_DEV / LOOKER_GIT_TOKEN_PROD (push access token)
#
# Usage: ./scripts/sync_looker_repo.sh <dev|prod>
set -euo pipefail

ENV="${1:?Usage: sync_looker_repo.sh <dev|prod>}"
if [[ "$ENV" != "dev" && "$ENV" != "prod" ]]; then
  echo "ERROR: env must be 'dev' or 'prod', got '$ENV'" >&2
  exit 1
fi

ENV_UPPER=$(echo "$ENV" | tr '[:lower:]' '[:upper:]')
REPO_URL_VAR="LOOKER_GIT_URL_${ENV_UPPER}"
TOKEN_VAR="LOOKER_GIT_TOKEN_${ENV_UPPER}"
REPO_URL="${!REPO_URL_VAR:?Missing CI variable ${REPO_URL_VAR}}"
TOKEN="${!TOKEN_VAR:?Missing CI variable ${TOKEN_VAR}}"

# Inject the token into the clone URL (works for github.com/gitlab.com/
# self-hosted HTTPS remotes using a PAT; adjust if your Looker git host
# uses a different auth scheme, e.g. deploy keys over SSH).
AUTH_URL=$(echo "$REPO_URL" | sed -E "s#https://#https://oauth2:${TOKEN}@#")

WORKDIR=$(mktemp -d)
trap 'rm -rf "$WORKDIR"' EXIT

echo "[sync-looker-${ENV}] cloning target Looker repo..."
git clone --quiet --depth 1 "$AUTH_URL" "$WORKDIR/target"

echo "[sync-looker-${ENV}] mirroring looker/ contents..."
rsync -a --delete --exclude='.git' "$(dirname "$0")/../looker/" "$WORKDIR/target/"

# Per-environment connection swap. Source of truth in this monorepo is
# always the prod connection name; dev's copy gets it swapped here rather
# than maintaining two near-duplicate model files.
if [[ "$ENV" == "dev" ]]; then
  echo "[sync-looker-${ENV}] swapping connection: bigquery_ecommerce_prod -> bigquery_ecommerce_dev"
  sed -i 's/bigquery_ecommerce_prod/bigquery_ecommerce_dev/' \
    "$WORKDIR/target/models/ecommerce.model.lkml"
fi

cd "$WORKDIR/target"
git config user.email "ci-bot@ecom-pipeline.local"
git config user.name "ecom-pipeline CI"
git add -A

if git diff --cached --quiet; then
  echo "[sync-looker-${ENV}] no LookML changes to sync, skipping commit/push."
  exit 0
fi

git commit --quiet -m "Sync LookML from ecom-batch-pipeline @ ${CI_COMMIT_SHA:-local} (${ENV})"
git push --quiet origin HEAD:main
echo "[sync-looker-${ENV}] pushed. Looker will pick this up via its Git integration webhook,"
echo "[sync-looker-${ENV}] and scripts/deploy_looker.py forces + validates the deploy below."
