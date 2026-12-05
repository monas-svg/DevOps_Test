# Cloud Run service with two containers (multi-container / sidecar):
#   - nginx  : ingress container, receives the traffic on 8080, serves static files
#   - php    : PHP-FPM sidecar on 127.0.0.1:9000, talks to Cloud SQL through a unix socket
# Docs: https://cloud.google.com/run/docs/deploying#sidecars
#       https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/cloud_run_v2_service

# Dedicated service account: least privilege instead of the default compute SA (which is Editor).
resource "google_service_account" "run" {
  project      = var.project_id
  account_id   = "${var.name_prefix}-run"
  display_name = "Cloud Run runtime (${var.name_prefix})"
}

# Needed to open the Cloud SQL connector socket.
resource "google_project_iam_member" "sql_client" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.run.email}"
}

# Read access to ONE secret only, not to every secret of the project.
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

  # Only the HTTP(S) load balancer can reach the service; the *.run.app URL is closed.
  # This is what lets us put Cloud Armor / a custom domain in front without a bypass.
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

    # ---- ingress container ----
    containers {
      name       = "nginx"
      image      = var.nginx_image
      depends_on = ["php"] # do not start nginx before php-fpm is ready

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

    # ---- php-fpm sidecar ----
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

      # php-fpm has no HTTP endpoint, so a TCP probe on the FastCGI port is the honest check.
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

# "Public" at the IAM level, but still only reachable through the load balancer
# because of the ingress setting above. The LB does not send an identity token,
# so the invoker permission has to be open.
resource "google_cloud_run_v2_service_iam_member" "invoker" {
  project  = var.project_id
  location = google_cloud_run_v2_service.this.location
  name     = google_cloud_run_v2_service.this.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}
