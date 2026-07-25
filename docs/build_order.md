# Build Order — First Deployment, Start to Finish

This is the literal, ordered sequence to take this template from an empty
GCP project to a live, monitored, BI-connected batch pipeline. Follow it
top to bottom for a first deployment; `docs/replication_checklist.md` is
the checklist to re-run per new source table after go-live.

## Phase 0 — Day-0 bootstrap (manual, once per environment)

**Start here:** `scripts/bootstrap_gcp.sh`

```bash
./scripts/bootstrap_gcp.sh dev  my-gcp-project-dev  us-central1
./scripts/bootstrap_gcp.sh prod my-gcp-project-prod us-central1
```

This is the one step Terraform and CI genuinely cannot do for themselves:
it enables the required GCP APIs, creates the Terraform remote-state
bucket, creates the CI/CD deploy service account + key, and creates empty
Secret Manager placeholders. **This is intentionally the only manual,
locally-run script in the whole project** — everything after this point
is either Terraform-managed or CI-managed.

After running it, do the manual fill-ins it prints out:
- populate the real source DB connection string and Slack webhook into
  Secret Manager,
- paste the generated key into your CI system as a masked/protected
  variable (`GCP_SA_KEY_DEV` / `GCP_SA_KEY_PROD`), then delete the local
  key file,
- fill in the real bucket/project values in
  `infrastructure/environments/{dev,prod}.backend.hcl` and `.tfvars`.

## Phase 1 — Infrastructure (Terraform)

```bash
make tf-plan ENV=dev     # infrastructure/{main,variables,gcs,bigquery,composer,outputs}.tf
make tf-apply ENV=dev
```

Creates: GCS buckets (raw + archive + pipeline artifacts, with lifecycle
tiering), all BigQuery datasets (raw/staging/snapshots/analytics/marts/
seeds), the watermark and DQ log tables, the Composer environment, and the
pipeline service account with scoped IAM.

## Phase 2 — Bronze DDL

```bash
make bronze-ddl ENV=dev   # runs ingestion/sql/bronze_ddl.sql
```

Idempotent (`CREATE TABLE IF NOT EXISTS`) — safe to re-run any time you add
a table.

## Phase 3 — Transformation layer (dbt)

```bash
make dbt-build ENV=dev    # dbt seed && dbt run --fail-fast && dbt test
```

Builds Silver (`dbt/models/staging/`), then Gold dimensions/facts
(`dbt/models/gold/`), then marts (`dbt/models/marts/`) — dbt resolves the
dependency order automatically via `ref()`. First run also needs
`dbt snapshot` once to seed the SCD2 history tables:

```bash
cd dbt && dbt snapshot --target dev
```

## Phase 4 — Orchestration (Composer)

Deployed automatically by CI (`ci/deploy-dev.gitlab-ci.yml`'s
`sync-orchestration-dev` job), or manually the first time:

```bash
gsutil -m rsync -r -d orchestration/dags <composer-dag-gcs-prefix>
gsutil -m rsync -r -d dbt <composer-dag-gcs-prefix>/dbt
gsutil -m rsync -r -d ingestion <composer-dag-gcs-prefix>/ingestion
```

Confirm all 5 DAGs appear and are unpaused in the Airflow UI:
`ecom_bronze_ingestion`, `ecom_silver_transform`, `ecom_snapshots`,
`ecom_gold_build`, `ecom_maintenance`.

## Phase 5 — Validation before trusting the data

```bash
make dq-check ENV=dev
```

Runs `monitoring/reconciliation.py`'s three checks (orphan FK %, revenue
reconciliation, row-count reconciliation) and logs to
`analytics_ecommerce.data_quality_log`. All three must pass. Also run the
`docs/runbooks/backfill.md` procedure for the initial historical load if
this is a go-live (not a from-empty dev sandbox).

## Phase 6 — BI (Looker)

**End here:** Looker deployment is now automated by CI (`deploy-looker-dev`
in `ci/deploy-dev.gitlab-ci.yml`, `deploy-looker-prod` in
`ci/deploy-prod.gitlab-ci.yml`) — every push to `main` (dev) or tagged,
approved release (prod) mirrors `looker/` into that environment's
Looker-connected repo and forces + validates a deploy via the Looker API.
See `scripts/sync_looker_repo.sh` and `scripts/deploy_looker.py`.

One-time manual setup, per environment (do this once, analogous to
`scripts/bootstrap_gcp.sh`):
1. Create two Looker projects: `ecom_batch_medallion_dev`,
   `ecom_batch_medallion_prod`, each with its own BigQuery connection
   (`bigquery_ecommerce_dev` / `bigquery_ecommerce_prod`).
2. Create two empty git repos (e.g. `ecom-analytics-looker-dev`/`-prod`)
   and connect each Looker project to its repo under Admin > Projects >
   Git Repository.
3. Add these masked/protected CI/CD variables in GitLab:
   `LOOKER_BASE_URL`, `LOOKER_GIT_URL_DEV`/`_PROD`,
   `LOOKER_GIT_TOKEN_DEV`/`_PROD`, `LOOKER_CLIENT_ID_DEV`/`_PROD`,
   `LOOKER_CLIENT_SECRET_DEV`/`_PROD`, `LOOKER_PROJECT_ID_DEV`/`_PROD`
   (values: the two project names from step 1).

After that, validate per environment:
- `Revenue Overview` and `Product Performance` dashboards render
- Each dashboard's primary tile numbers match the corresponding row in
  `analytics_ecommerce.data_quality_log` for the same date

**This is the actual finish line** — the point at which a business
stakeholder can open Looker and self-serve against governed, tested,
reconciled numbers with no further engineering involvement. Everything
built to get here (extraction → Bronze → Silver → SCD2 → Gold → marts →
DQ) exists to support this one moment.

## Repeat for prod

Same phases, but Phase 1 onward run through the tagged, approval-gated
`ci/deploy-prod.gitlab-ci.yml` pipeline instead of local commands — see
`docs/deployment_guide.md` → "Cutting a prod release."

## Ongoing operation (post go-live)

Nothing further needs to be "run" — the 5 Composer DAGs take over on
their schedules (Bronze every 30 min, Silver every 30 min, Snapshots
daily, Gold daily, Maintenance weekly). Your ongoing touch points are:
- `docs/runbooks/incident_response.md` when a Slack alert fires
- `docs/replication_checklist.md` when a new source table needs adding
- `docs/business_requirements.md` when a new business question needs a
  new mart/dashboard
