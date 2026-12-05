output "bucket_name" {
  value = google_storage_bucket.static.name
}

output "bucket_url" {
  value = google_storage_bucket.static.url
}
