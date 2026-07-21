# Deployment Guide — Dev → Prod Promotion (GitLab CI)

## Environment topology

This template uses **separate GCP projects per environment** (not
separate datasets in one project) — the strongest isolation boundary
available: separate IAM, separate billing visibility, separate quotas, and
zero risk of a dev job accidentally writing to a prod table.

| Environment | GCP project | Composer | Purpose |
|---|---|---|---|
| dev | `my-gcp-project-dev` (set in `infrastructure/environments/dev.tfvars`) | Small, torn down/rebuilt freely | Feature development, dbt model iteration, DAG testing |
| prod | `my-gcp-project-prod` (set in `infrastructure/environments/prod.tfvars`) | Small→Medium, protected | Live client data, BI dashboards, SLAs |

Add a `staging.tfvars` following the same pattern if you need a third tier
before prod.

## What lives where

- **Terraform state**: physically separate GCS buckets per environment
  (`environments/dev.backend.hcl` / `prod.backend.hcl`) —
  `terraform init -backend-config=environments/<env>.backend.hcl`.
- **dbt targets**: `dev` and `prod` in `dbt/profiles.yml` (committed —
  every value resolves from an env var, so it never contains a secret),
  each pointing at its own `GCP_PROJECT`, with different `priority`
  (interactive vs batch) and `maximum_bytes_billed` caps.
- **Composer DAGs**: deployed to each environment's own Composer GCS
  `dags/` folder — never shared.

## Pipeline structure (`.gitlab-ci.yml` + `ci/*.yml`)

```
 feature branch ──MR──▶ main (protected branch)
         │                  │
         │ validate stage:  │ deploy-dev stage (auto, no gate):
         │ lint, unit tests,│   terraform apply -var-file=dev.tfvars
         │ dbt build        │   dbt seed/run/test --target dev
         │ --target dev,    │   sync DAGs to dev Composer
         │ terraform plan   │
         │ (dev AND prod)   │
         ▼                  ▼
     MR review          dev environment now reflects main
                                   │
                        push a tag: v1.2.0
                                   ▼
                        deploy-prod stage:
                          1. `approve-prod-deploy` — a `when: manual` job
                             tied to the `production` Protected Environment.
                             Only authorized users/groups (configured under
                             Settings -> CI/CD -> Protected Environments)
                             can click "Run" on this job. On GitLab
                             Premium/Ultimate, add Required Approvals for a
                             second reviewer.
                          2. terraform apply -var-file=prod.tfvars
                          3. dbt seed/run/test --target prod
                          4. sync DAGs to prod Composer
                          5. Slack notification
```

### `ci/validate.gitlab-ci.yml` — runs on every MR and branch push
Lints Python, runs unit tests (`tests/`), does `dbt parse` + `dbt compile`
+ `dbt build --target dev`, and produces (but never applies) a
`terraform plan` for **both** dev and prod as a reviewable MR artifact —
reviewers see the prod blast radius before merge, even though nothing
prod-affecting runs yet.

### `ci/deploy-dev.gitlab-ci.yml` — runs automatically on push to `main`
No approval gate — dev is meant to move fast and be disposable.

### `ci/deploy-prod.gitlab-ci.yml` — runs on a version tag (`v*.*.*`)
The `approve-prod-deploy` job is `when: manual` and tied to the
`production` GitLab Environment. Downstream jobs (`needs:
["approve-prod-deploy"]`) won't run until that manual job is triggered and
succeeds — this is GitLab's equivalent of GitHub's required-reviewer gate.

## One-time GitLab setup checklist

- [ ] Create two GCP projects (or reuse existing ones), one per environment
- [ ] Create two Terraform state buckets, fill in
      `environments/{dev,prod}.backend.hcl`
- [ ] Create two GCP service accounts (CI/CD deploy identities); store
      their JSON keys as **masked, protected** CI/CD variables:
      `GCP_SA_KEY_DEV`, `GCP_SA_KEY_PROD` (Settings -> CI/CD -> Variables)
- [ ] Add `SLACK_WEBHOOK_PROD` as a masked CI/CD variable
- [ ] Under Settings -> CI/CD -> Protected Environments, add `production`
      and restrict deploy access to your release-managers group/role
      (add Required Approvals here too if on Premium/Ultimate)
- [ ] Under Settings -> Repository -> Protected branches, protect `main`;
      under Protected tags, protect `v*` so only authorized users can push
      release tags
- [ ] Fill in real `project_id` values in both `.tfvars` files
- [ ] Run `terraform init` + `terraform apply -var-file=environments/dev.tfvars`
      locally once to bootstrap dev, then let `deploy-dev` take over
- [ ] Never run `terraform apply -var-file=environments/prod.tfvars` from a
      local machine — always go through the tagged pipeline's approval gate

## Local development loop (before opening an MR)

```bash
export PIPELINE_ENV=dev GCP_PROJECT=my-gcp-project-dev
make dev-setup        # installs deps, dbt deps
make dbt-run ENV=dev
make dbt-test ENV=dev
make tf-plan ENV=dev
```
See the `Makefile` at the repo root for the full command list — day-to-day
commands are identical regardless of which CI system is wired up.

## Cutting a prod release

```bash
git checkout main && git pull
git tag v1.3.0
git push origin v1.3.0
```
This triggers the `deploy-prod` stage; go to CI/CD -> Pipelines, find the
tag pipeline, and click **Run** on `approve-prod-deploy` (only visible/
clickable to users authorized on the `production` protected environment).
