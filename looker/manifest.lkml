project_name: "ecom_batch_medallion"

# Deployed as TWO separate Looker projects (matches every other env split
# in this repo — separate GCP projects, separate secrets, separate IAM
# groups): "ecom_batch_medallion_dev" and "ecom_batch_medallion_prod".
# Each is Git-connected to its own standalone repo, kept in sync with this
# looker/ folder by CI — see:
#   scripts/sync_looker_repo.sh   (mirrors looker/ -> the env's Looker repo)
#   scripts/deploy_looker.py      (forces deploy + validates via Looker API)
#   ci/deploy-dev.gitlab-ci.yml   -> deploy-looker-dev
#   ci/deploy-prod.gitlab-ci.yml  -> deploy-looker-prod
# One-time manual setup per environment (create the target repo, connect
# it in Looker Admin > Projects, add the CI variables) is documented at
# the top of scripts/sync_looker_repo.sh.

constant: BQ_PROJECT_DEV {
  value: "my-gcp-project-dev"
}

constant: BQ_PROJECT_PROD {
  value: "my-gcp-project-prod"
}
