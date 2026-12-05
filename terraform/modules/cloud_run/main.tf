# Cloud Run service with two containers (the "sidecar" setup):
#   nginx  receives the traffic on 8080 and serves the static files
#   php    is the php-fpm sidecar on port 9000, it talks to Cloud SQL through a unix socket
# See https://cloud.google.com/run/docs/deploying#sidecars
# and https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/cloud_run_v2_service

# Own service account for the service. The default compute one has the Editor role, way too much.
resource "google_service_account" "run" {
  project      = var.project_id
  account_id   = "${var.name_prefix}-run"
  display_name = "Cloud Run runtime (${var.name_prefix})"
}

# Lets the service open the Cloud SQL connector socket.
resource "google_project_iam_member" "sql_client" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.run.email}"
}

# Access to this one secret only, not to every secret in the project.
resource "google_secret_manager_secret_iam_member" "db_password" {
  project   = var.project_id
  secret_id = var.db_password_secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.run.email}"
}

resource "google_cloud_run_v2_service" "this" {
  project             = var.project_id
  name                = var.name_prefix
  location            = var.region
  deletion_protection = var.deletion_protection
  labels              = var.labels

  # Only the load balancer can reach the service, the *.run.app URL is closed.
  # That way a WAF or a custom domain put in front of it cannot be bypassed.
  ingress = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"

  template {
    service_account = google_service_account.run.email
    timeout         = "30s"

    scaling {
      min_instance_count = var.min_instances
      max_instance_count = var.max_instances
    }

    volumes {
      name = "cloudsql"
      cloud_sql_instance {
        instances = [var.cloudsql_connection_name]
      }
    }

    # nginx, the container that receives the traffic
    containers {
      name       = "nginx"
      image      = var.nginx_image
      depends_on = ["php"] # nginx waits for php to be up

      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "256Mi"
        }
      }

      startup_probe {
        http_get {
          path = "/nginx-health"
        }
        period_seconds    = 2
        timeout_seconds   = 1
        failure_threshold = 10
      }
    }

    # php-fpm sidecar
    containers {
      name  = "php"
      image = var.php_image

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }

      env {
        name  = "APP_ENV"
        value = var.environment
      }
      env {
        name  = "DB_SOCKET"
        value = "/cloudsql/${var.cloudsql_connection_name}"
      }
      env {
        name  = "DB_NAME"
        value = var.db_name
      }
      env {
        name  = "DB_USER"
        value = var.db_user
      }
      env {
        name = "DB_PASSWORD"
        value_source {
          secret_key_ref {
            secret  = var.db_password_secret_id
            version = "latest"
          }
        }
      }

      volume_mounts {
        name       = "cloudsql"
        mount_path = "/cloudsql"
      }

      # php-fpm does not speak HTTP, so the probe is a plain TCP check on the FastCGI port.
      startup_probe {
        tcp_socket {
          port = 9000
        }
        period_seconds    = 2
        timeout_seconds   = 1
        failure_threshold = 15
      }
    }
  }

  depends_on = [
    google_project_iam_member.sql_client,
    google_secret_manager_secret_iam_member.db_password,
  ]
}

# Public at the IAM level, but still only reachable through the load balancer because of
# the ingress setting above. The load balancer does not send an identity token, so the
# invoker role has to be given to allUsers.
resource "google_cloud_run_v2_service_iam_member" "invoker" {
  project  = var.project_id
  location = google_cloud_run_v2_service.this.location
  name     = google_cloud_run_v2_service.this.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}
