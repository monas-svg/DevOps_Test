# Root module: it just wires the modules together.
# The order comes from the references between resources, plus a depends_on on the API enablement.

locals {
  name_prefix = "${var.app_name}-${var.environment}"

  labels = {
    app         = var.app_name
    environment = var.environment
    managed_by  = "terraform"
  }

  # an image path looks like <region>-docker.pkg.dev/<project>/<repo>/<image>:<tag>
  registry_url = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.app.repository_id}"
}

# Only created when create_project = true. Most of the time the project already exists.
resource "google_project" "this" {
  count           = var.create_project ? 1 : 0
  project_id      = var.project_id
  name            = var.project_id
  billing_account = var.billing_account
  org_id          = var.org_id
  labels          = local.labels
}

# Enable the APIs ourselves. A new project has none on, and the first apply fails
# with a confusing 403 otherwise.
# See https://cloud.google.com/service-usage/docs/enable-disable
resource "google_project_service" "apis" {
  for_each = toset([
    "run.googleapis.com",
    "sqladmin.googleapis.com",
    "compute.googleapis.com",
    "secretmanager.googleapis.com",
    "artifactregistry.googleapis.com",
    "iam.googleapis.com",
    "cloudbuild.googleapis.com",
  ])

  project            = var.project_id
  service            = each.value
  disable_on_destroy = false # on destroy, leave the APIs on in case something else uses them

  depends_on = [google_project.this]
}

resource "google_artifact_registry_repository" "app" {
  project       = var.project_id
  location      = var.region
  repository_id = local.name_prefix
  description   = "Container images for ${local.name_prefix}"
  format        = "DOCKER"
  labels        = local.labels

  # Untagged images pile up, so drop them after a week.
  # See https://cloud.google.com/artifact-registry/docs/repositories/cleanup-policy
  cleanup_policies {
    id     = "delete-untagged"
    action = "DELETE"
    condition {
      tag_state  = "UNTAGGED"
      older_than = "604800s"
    }
  }

  depends_on = [google_project_service.apis]
}

# Cloud SQL instance, database, user and the password secret.
module "cloud_sql" {
  source = "./modules/cloud_sql"

  project_id          = var.project_id
  region              = var.region
  name_prefix         = local.name_prefix
  database_name       = var.db_name
  database_user       = var.db_user
  tier                = var.db_tier
  high_availability   = var.db_high_availability
  deletion_protection = var.protect_data
  labels              = local.labels

  depends_on = [google_project_service.apis]
}

# Bucket for the static files.
module "static_bucket" {
  source = "./modules/storage"

  project_id    = var.project_id
  bucket_name   = var.static_bucket_name
  location      = var.bucket_location
  force_destroy = !var.protect_data
  labels        = local.labels

  depends_on = [google_project_service.apis]
}

# The Cloud Run service (nginx + php-fpm). The image tag is what a deploy changes.
module "cloud_run" {
  source = "./modules/cloud_run"

  project_id               = var.project_id
  region                   = var.region
  name_prefix              = local.name_prefix
  environment              = var.environment
  php_image                = "${local.registry_url}/php:${var.image_tag}"
  nginx_image              = "${local.registry_url}/nginx:${var.image_tag}"
  cloudsql_connection_name = module.cloud_sql.connection_name
  db_name                  = module.cloud_sql.database_name
  db_user                  = module.cloud_sql.database_user
  db_password_secret_id    = module.cloud_sql.password_secret_id
  min_instances            = var.min_instances
  max_instances            = var.max_instances
  deletion_protection      = var.protect_data
  labels                   = local.labels

  depends_on = [google_project_service.apis]
}

# Load balancer in front of Cloud Run and the bucket.
module "load_balancer" {
  source = "./modules/load_balancer"

  project_id             = var.project_id
  region                 = var.region
  name_prefix            = local.name_prefix
  cloud_run_service_name = module.cloud_run.service_name
  static_bucket_name     = module.static_bucket.bucket_name
  domain                 = var.domain
}
