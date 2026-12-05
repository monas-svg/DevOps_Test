#!/usr/bin/env bash
# One-shot: creates the GCS bucket that holds the Terraform state.
# Terraform cannot create its own backend, so this is done once, by hand.
#
# Usage: scripts/bootstrap-state.sh <project-id> [location]
set -Eeuo pipefail

PROJECT_ID="${1:?usage: $0 <project-id> [location]}"
LOCATION="${2:-EU}"
BUCKET="${PROJECT_ID}-tfstate"

if gcloud storage buckets describe "gs://${BUCKET}" --project "${PROJECT_ID}" >/dev/null 2>&1; then
  echo "Bucket gs://${BUCKET} already exists, nothing to do."
  exit 0
fi

gcloud storage buckets create "gs://${BUCKET}" \
  --project "${PROJECT_ID}" \
  --location "${LOCATION}" \
  --uniform-bucket-level-access \
  --public-access-prevention

# Versioning = undo button if a state file is ever corrupted or overwritten.
gcloud storage buckets update "gs://${BUCKET}" --versioning

echo "State bucket ready: gs://${BUCKET}"
echo "Put it in terraform/environments/<env>.backend.hcl (bucket = \"${BUCKET}\")."
