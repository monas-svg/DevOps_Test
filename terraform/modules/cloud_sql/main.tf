# Cloud SQL for MySQL, the application database and user, and the password in Secret Manager.
# See https://cloud.google.com/sql/docs/mysql/create-instance
# and https://registry.terraform.io/providers/hashicorp/google/latest/docs/resources/sql_database_instance

# A deleted instance name stays reserved for about a week, so destroy then apply with a
# fixed name fails. A short random suffix avoids that.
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
      start_time                     = "02:00" # UTC, quiet hours
      binary_log_enabled             = true    # needed for point-in-time recovery on MySQL
      transaction_log_retention_days = 7
      backup_retention_settings {
        retained_backups = var.backup_retention_count
      }
    }

    ip_configuration {
      # The instance has a public IPv4 but no authorized network, so nobody can reach it
      # directly. Cloud Run goes through the Cloud SQL connector (unix socket), which uses
      # IAM and mTLS. A private IP with Direct VPC egress would be stricter, it is in the
      # README list of next steps.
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

# The password is never in a tfvars file or in the pipeline. Terraform generates it, gives
# it to MySQL and stores it in Secret Manager, which is where the app reads it. It does end
# up in the Terraform state, so the state bucket is locked down.
resource "random_password" "db" {
  length  = 32
  special = false # special characters cause quoting problems in DSNs
}

resource "google_sql_user" "app" {
  project  = var.project_id
  instance = google_sql_database_instance.this.name
  name     = var.database_user
  password = random_password.db.result
  host     = "%" # connector connections show up as cloudsqlproxy~<ip>, '%' covers that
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
