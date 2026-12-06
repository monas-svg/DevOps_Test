terraform {
  required_version = ">= 1.6"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.12"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Remote state in a GCS bucket. Locking is built in, no extra lock table like on AWS.
  # Bucket and prefix are not hardcoded, so the same code serves every environment:
  #   terraform init -backend-config=environments/dev.backend.hcl
  # scripts/bootstrap-state.sh creates the bucket (Terraform cannot create its own backend).
  # See https://cloud.google.com/docs/terraform/resource-management/store-state
  backend "gcs" {}
}

provider "google" {
  project = var.project_id
  region  = var.region
}
