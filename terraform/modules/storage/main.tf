# Bucket for static assets, fronted by the load balancer (backend bucket + Cloud CDN).
# Docs: https://cloud.google.com/storage/docs/creating-buckets
#       https://cloud.google.com/load-balancing/docs/backend-bucket

resource "google_storage_bucket" "static" {
  project                     = var.project_id
  name                        = var.bucket_name # globally unique, hence a variable
  location                    = var.location
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  force_destroy               = var.force_destroy
  labels                      = var.labels

  versioning {
    enabled = true # cheap safety net against a bad deploy overwriting assets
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

# Static assets are public by nature (CSS, JS, images). Read-only, objects only:
# allUsers cannot list the bucket nor write to it.
# If an org policy forbids allUsers (domain restricted sharing), see the README troubleshooting.
resource "google_storage_bucket_iam_member" "public_read" {
  count  = var.public_read ? 1 : 0
  bucket = google_storage_bucket.static.name
  role   = "roles/storage.objectViewer"
  member = "allUsers"
}
