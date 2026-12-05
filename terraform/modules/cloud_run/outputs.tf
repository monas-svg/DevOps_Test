output "service_name" {
  value = google_cloud_run_v2_service.this.name
}

output "service_uri" {
  description = "run.app URL. Not reachable from the internet (ingress is LB-only)."
  value       = google_cloud_run_v2_service.this.uri
}

output "service_account_email" {
  value = google_service_account.run.email
}
