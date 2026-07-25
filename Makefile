# Makefile — unified entrypoints for local dev, testing, and manual ops.
# Prod changes should go through ci/deploy-prod.gitlab-ci.yml (tag + manual
# approval gate), not this Makefile — these targets exist for dev iteration
# and break-glass ops.

ENV ?= dev
PROJECT ?= my-gcp-project-$(ENV)

.PHONY: dev-setup lint unit-test dbt-deps dbt-run dbt-test dbt-build dbt-full-refresh \
        tf-init tf-plan tf-apply bronze-ddl estimate-cost backfill-table dq-check help

help:
	@echo "Common targets (override ENV=dev|prod, default dev):"
	@echo "  make dev-setup            Install Python + dbt dependencies"
	@echo "  make lint                 Run ruff over ingestion/monitoring/orchestration"
	@echo "  make unit-test            Run pytest unit tests"
	@echo "  make bronze-ddl ENV=dev   Apply Bronze DDL (idempotent CREATE TABLE IF NOT EXISTS)"
	@echo "  make dbt-run ENV=dev      dbt run against ENV"
	@echo "  make dbt-test ENV=dev     dbt test against ENV"
	@echo "  make dbt-build ENV=dev    dbt seed + run + test against ENV"
	@echo "  make tf-plan ENV=dev      terraform plan for ENV (never applies)"
	@echo "  make tf-apply ENV=dev     terraform apply for ENV (dev only — prod goes via CI)"
	@echo "  make estimate-cost FILE=path/to/query.sql   Dry-run cost estimate"
	@echo "  make backfill-table TABLE=orders ENV=dev    Manually trigger one table's extraction"
	@echo "  make dq-check ENV=dev     Run the DQ reconciliation suite manually"
	@echo "  make deploy-looker ENV=dev   Manually sync + deploy LookML (dev only, prod via CI)"

dev-setup:
	pip install -r ingestion/requirements.txt
	pip install dbt-bigquery==1.7.* ruff pytest
	cd dbt && dbt deps

lint:
	ruff check ingestion/ monitoring/ orchestration/dags/ tests/

unit-test:
	PYTHONPATH=. pytest tests/ -v

bronze-ddl:
	bq query --use_legacy_sql=false --project_id=$(PROJECT) < ingestion/sql/bronze_ddl.sql

dbt-deps:
	cd dbt && dbt deps

dbt-run:
	cd dbt && dbt run --target $(ENV) --fail-fast

dbt-test:
	cd dbt && dbt test --target $(ENV)

dbt-build:
	cd dbt && dbt seed --target $(ENV) && dbt run --target $(ENV) --fail-fast && dbt test --target $(ENV)

dbt-full-refresh:
	cd dbt && dbt run --target $(ENV) --full-refresh --fail-fast

tf-init:
	cd infrastructure && terraform init -backend-config=environments/$(ENV).backend.hcl

tf-plan: tf-init
	cd infrastructure && terraform plan -var-file=environments/$(ENV).tfvars

tf-apply: tf-init
	@if [ "$(ENV)" = "prod" ]; then \
		echo "Refusing local apply against prod — push a tag and use ci/deploy-prod.gitlab-ci.yml"; exit 1; \
	fi
	cd infrastructure && terraform apply -var-file=environments/$(ENV).tfvars

estimate-cost:
	PYTHONPATH=. python scripts/estimate_query_cost.py $(FILE)

backfill-table:
	PIPELINE_ENV=$(ENV) GCP_PROJECT=$(PROJECT) PYTHONPATH=. python -m ingestion.run_extraction --table $(TABLE)

dq-check:
	PIPELINE_ENV=$(ENV) GCP_PROJECT=$(PROJECT) PYTHONPATH=. python -c "from monitoring.reconciliation import run_all_checks; print(run_all_checks())"

deploy-looker:
	@if [ "$(ENV)" = "prod" ]; then \
		echo "Refusing local Looker deploy against prod — push a tag and use ci/deploy-prod.gitlab-ci.yml"; exit 1; \
	fi
	./scripts/sync_looker_repo.sh $(ENV)
	python scripts/deploy_looker.py --env $(ENV)
