# Enterprise Batch Medallion Pipeline (GCP: GCS + BigQuery + dbt + Composer)

A **fully reusable, production-grade batch data pipeline template** implementing the
Medallion Architecture (Bronze → Silver → Gold) on Google Cloud. This is the batch-only
extraction from a full e-commerce analytics platform, stripped of all streaming/Pub/Sub
components, and generalized so it can be replicated on **any** enterprise batch source
(ERP, CRM, PostgreSQL/MySQL OLTP, SaaS APIs, flat file drops, etc.) by editing a single
YAML config file — no code changes required for new tables.

## Why this design

| Concern | Decision | Reason |
|---|---|---|
| Ingestion pattern | Incremental watermark-based pulls, Parquet on GCS | Cheap, columnar, schema-evolvable, replayable |
| Idempotency | `_row_hash` de-dup + `MERGE` everywhere, no `INSERT` on re-run | Safe to re-run any task/day without duplicating or corrupting data |
| Bronze | Append-only, partitioned by ingestion date, PERMISSIVE schema | Full audit trail / disaster-recovery source of truth |
| Silver | Incremental dbt models, 3-day lookback merge | Handles late-arriving updates cheaply without full-table rebuilds |
| Gold | Star schema, SCD Type 2 via dbt snapshots (only where needed) | Balances storage cost vs. historical reporting need |
| Partitioning/Clustering | Every large table partitioned by date + clustered by high-cardinality join/filter key | Partition pruning + clustering cuts bytes scanned → directly cuts BigQuery cost |
| Cost control | Table expiration, partition filter requirement, `--dry-run` cost gating, slot/on-demand guidance | BigQuery cost is dominated by bytes scanned; this is optimized end-to-end |
| Orchestration | Cloud Composer (Airflow) DAGs, one per Medallion layer, sensor-linked | Failure isolation, independent retries, clean backfill story |
| Monitoring | Data-quality log table + Airflow SLA/failure alerts + row/revenue reconciliation | Turns silent data quality regressions into paged incidents |

## Where to start

**First deployment?** Follow `docs/build_order.md` — the exact ordered
sequence from `scripts/bootstrap_gcp.sh` (the one manual, one-time script)
through to a working Looker dashboard, with the precise command at every
step. Everything else in this README is reference material for once
you're up and running.

## Repository layout

```
ecom-batch-pipeline/
├── ingestion/          # Python extractors: source (JDBC/API) -> GCS Parquet, watermark-driven
├── dbt/                # All SQL transformation: staging (Silver), snapshots (SCD2), gold (facts/dims), marts
├── orchestration/      # Airflow DAGs for Composer: bronze, silver, snapshots, gold, DQ, maintenance
├── infrastructure/     # Terraform: GCS buckets, BQ datasets/tables, Composer, IAM — one tfvars per env
├── looker/             # LookML: model, explores, views, dashboards — the BI layer stakeholders actually use
├── monitoring/         # DQ log schema, reconciliation checks, alerting hooks, monitoring dashboard SQL
├── scripts/            # One-off / operational scripts (backfill, cost estimator, dry-run validator)
├── tests/              # Pytest unit tests (pure logic, no GCP calls — safe to run in CI on every MR)
├── .gitlab-ci.yml       # Root pipeline: includes ci/validate, ci/deploy-dev, ci/deploy-prod
├── ci/                  # validate.gitlab-ci.yml (MR checks), deploy-dev (auto), deploy-prod (approval-gated)
├── Makefile            # One command per common dev/ops task, environment-parameterized
└── docs/               # Architecture, business requirements traceability, deployment guide,
                         # replication checklist, cost optimization, runbooks
```

## Business-driven, not just technical

Every mart in this template maps to a named business question and a named
owner — see `docs/business_requirements.md` for the full traceability
matrix (revenue → Finance, product performance/margin → Merchandising,
cohort retention → Growth) and the pattern for extending it on a new
engagement. Every mart ships with a Looker dashboard (`looker/dashboards/`)
— a mart without a dashboard is considered unfinished.

## Environments & deployment

Dev and prod are **separate GCP projects**, deployed via GitLab CI:
- `ci/deploy-dev.gitlab-ci.yml` auto-deploys on push to `main` (Terraform + dbt + DAG sync).
- `ci/deploy-prod.gitlab-ci.yml` runs on a version tag, gated behind a
  `when: manual` job tied to a Protected Environment (`production`) —
  no local `terraform apply` ever touches prod.

Full walkthrough, one-time GitLab setup checklist, and the local dev loop
are in `docs/deployment_guide.md`. Day-to-day commands are in the
`Makefile` (`make dbt-run ENV=dev`, `make tf-plan ENV=prod`,
`make dq-check ENV=dev`, etc).

## How to replicate this on a new project

1. Edit `ingestion/config/tables.yml` — declare each source table, its incremental
   (watermark) column, and its natural/primary key. Nothing else in `ingestion/` changes.
2. Edit `infrastructure/variables.tf` — set `project_id`, `region`, `env`, bucket/dataset
   naming prefix.
3. Run `terraform apply` in `infrastructure/` to provision GCS buckets, BQ datasets
   (raw/staging/analytics/marts), the watermark control table, and Composer.
4. Add one `stg_<table>.sql` per source table in `dbt/models/staging/` (template
   provided) — this is the only manual SQL work per new table.
5. Decide SCD strategy per dimension using `docs/architecture.md` §4 decision tree,
   add a `snap_<entity>.sql` snapshot only for genuine SCD Type 2 dimensions.
6. Deploy the four DAGs in `orchestration/dags/` to Composer's `dags/` GCS folder.
7. Run `docs/runbooks/backfill.md` procedure for historical load, then let the DAGs
   take over incrementally.

See `docs/replication_checklist.md` for the full phase-by-phase checklist.

# Update Package — New Marts + Production Readiness Fixes

Drop these files into your existing `ecom-batch-pipeline` project at the same
relative paths (they overlay/replace, they don't create a new project).

## What's new: 3 additional marts

| Mart | Business question | Owner |
|---|---|---|
| `mart_customer_ltv` | Which customers are most valuable, and which valuable customers are at risk of churning? | Growth / CRM |
| `mart_basket_affinity` | Which products are bought together, for cross-sell/bundle decisions? | Merchandising |
| `mart_geo_performance` | Which regions/countries are growing or declining? | Regional Ops / Marketing |

Each ships with a Looker view; `mart_customer_ltv` additionally ships with a
full dashboard (`customer_ltv_rfm.dashboard.lookml`) since it's the one with
a recurring, no-questions-asked stakeholder audience (Growth/CRM checking
segments regularly). The other two are analyst-facing explores by design —
see the updated rule in `docs/business_requirements.md` §4.

## What's fixed: production-readiness bugs found by actually running `dbt parse`

Before adding anything new, the full project was validated with a real dbt
installation (`dbt parse --no-partial-parse` against all 21 models, 3
snapshots, 71 tests, 7 sources). This caught two real defects that would
otherwise have surfaced during the first real dev deploy:

1. **`dbt/snapshots/snap_customers.sql`** — a `--` SQL-style comment was
   placed inside a Jinja `config()` block. Jinja doesn't understand `--`
   comments (only `{# ... #}`), so this was a hard compilation error, not a
   style nit. Fixed by moving the comment to a proper Jinja comment block
   above `config()`.
2. **Deprecated YAML syntax across `_sources.yml`, `staging/schema.yml`,
   `gold/schema.yml`, `marts/schema.yml`** — `freshness`/`loaded_at_field`
   as top-level source properties, and generic test arguments not nested
   under `arguments:`. Both still worked in dbt 1.11 but only as
   deprecation warnings that will become hard errors on the next dbt major
   version. All fixed to current syntax.

After these fixes, `dbt parse` runs clean: **zero errors, zero warnings.**

## Also updated

- `monitoring/reconciliation.py` — added a revenue-reconciliation check for
  `mart_customer_ltv` (its dashboard is now live, so per the project's own
  rule it needs a DQ check like every other dashboard-facing mart).
- `docs/business_requirements.md` — traceability matrix extended with the
  3 new marts, plus a clarified rule distinguishing "needs a fixed
  dashboard" from "needs an explore" so this doesn't become ambiguous on a
  future engagement.

## How to apply

```bash
# from the root of your existing ecom-batch-pipeline checkout
cp -r ecom-batch-pipeline-updates/* .
cd dbt && dbt deps && dbt parse --profiles-dir . --no-partial-parse
# expect: zero errors, zero warnings
make dbt-build ENV=dev
make dq-check ENV=dev
```

See `Testing_and_Deployment_Commands.pdf` (delivered separately) for the
full ordered command sequence from local validation through prod release.
