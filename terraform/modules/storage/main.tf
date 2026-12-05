# Bucket for the static files, served by the load balancer (backend bucket + Cloud CDN).
# See https://cloud.google.com/storage/docs/creating-buckets
# and https://cloud.google.com/load-balancing/docs/backend-bucket

resource "google_storage_bucket" "static" {
  project                     = var.project_id
  name                        = var.bucket_name # globally unique, so it is a variable
  location                    = var.location
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  force_destroy               = var.force_destroy
  labels                      = var.labels

  versioning {
    enabled = true # cheap protection against a bad deploy overwriting the files
  }

  lifecycle_rule {
    condition {
      num_newer_versions = 3
      with_state         = "ARCHIVED"
    }
    action {
      type = "Delete"
    }
  }

  cors {
    origin          = var.cors_origins
    method          = ["GET", "HEAD"]
    response_header = ["Content-Type"]
    max_age_seconds = 3600
  }
}

# Static files are public anyway (CSS, JS, images). objectViewer only: allUsers can read the
# objects but cannot list the bucket or write to it. If an org policy blocks allUsers
# (domain restricted sharing), see the troubleshooting part of the README.
resource "google_storage_bucket_iam_member" "public_read" {
  count  = var.public_read ? 1 : 0
  bucket = google_storage_bucket.static.name
  role   = "roles/storage.objectViewer"
  member = "allUsers"
}
