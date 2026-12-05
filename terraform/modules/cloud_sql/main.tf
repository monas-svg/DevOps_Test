# Cloud SQL for MySQL + application database/user + the password stored in Secret Manager.
# Docs: https://cloud.google.com/sql/docs/mysql/create-instance
#       https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/sql_database_instance

# Instance names are reserved for ~1 week after deletion, so a destroy/apply cycle
# with a fixed name fails. A short random suffix avoids that annoying trap.
resource "random_id" "suffix" {
  byte_length = 2
}

resource "google_sql_database_instance" "this" {
  project             = var.project_id
  name                = "${var.name_prefix}-mysql-${random_id.suffix.hex}"
  region              = var.region
  database_version    = var.database_version
  deletion_protection = var.deletion_protection

  settings {
    tier              = var.tier
    availability_type = var.high_availability ? "REGIONAL" : "ZONAL"
    disk_type         = "PD_SSD"
    disk_size         = var.disk_size_gb
    disk_autoresize   = true
    user_labels       = var.labels

    backup_configuration {
      enabled                        = true
      start_time                     = "02:00" # UTC, low traffic window
      binary_log_enabled             = true    # required for point-in-time recovery on MySQL
      transaction_log_retention_days = 7
      backup_retention_settings {
        retained_backups = var.backup_retention_count
      }
    }

    ip_configuration {
      # Public IPv4 is enabled but NO authorized network is configured, so nothing can
      # reach it directly. Cloud Run goes through the Cloud SQL connector (unix socket),
      # which authenticates with IAM and encrypts with mTLS.
      # The stricter alternative is private IP + Direct VPC egress, see extra.md.
      ipv4_enabled = true
      ssl_mode     = "ENCRYPTED_ONLY"
    }

    maintenance_window {
      day          = 7 # Sunday
      hour         = 3
      update_track = "stable"
    }

    insights_config {
      query_insights_enabled = true
    }
  }
}

resource "google_sql_database" "app" {
  project  = var.project_id
  instance = google_sql_database_instance.this.name
  name     = var.database_name
  charset  = "utf8mb4"
}

# The password never appears in a tfvars file or in the pipeline: Terraform
# generates it, MySQL gets it, and the app reads it from Secret Manager.
# (It does live in the Terraform state, which is why the state bucket is locked down.)
resource "random_password" "db" {
  length  = 32
  special = false # avoids quoting headaches in DSNs
}

resource "google_sql_user" "app" {
  project  = var.project_id
  instance = google_sql_database_instance.this.name
  name     = var.database_user
  password = random_password.db.result
  host     = "%" # Cloud SQL connector connections arrive as 'cloudsqlproxy~<ip>', % covers it
}

resource "google_secret_manager_secret" "db_password" {
  project   = var.project_id
  secret_id = "${var.name_prefix}-db-password"
  labels    = var.labels

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "db_password" {
  secret      = google_secret_manager_secret.db_password.id
  secret_data = random_password.db.result
}
