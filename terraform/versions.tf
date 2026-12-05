terraform {
  required_version = ">= 1.6"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Remote state in a GCS bucket (locking is built in, no extra table needed like on AWS).
  # The bucket/prefix are NOT hardcoded so one codebase serves every environment:
  #   terraform init -backend-config=environments/dev.backend.hcl
  # The bucket itself is created by scripts/bootstrap-state.sh (chicken-and-egg).
  # Docs: https://cloud.google.com/docs/terraform/resource-management/store-state
  backend "gcs" {}
}

provider "google" {
  project = var.project_id
  region  = var.region
}
