terraform {
  required_version = ">= 1.5.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.10"
    }
  }

  # Remote state : intentionally left partial. Initialize per environment with;
  #   terraform init -backend-config=environments/dev.backend.hcl
  #   terraform init -backend-config=environments/prod.backend.hcl
  # This keeps dev and prod state files in physically separate GCS
  # locations/buckets, so a mistaken `apply` can never touch the wrong
  # environment's state.
  backend "gcs" {}
}

provider "google" {
  project = var.project_id
  region  = var.region
}
