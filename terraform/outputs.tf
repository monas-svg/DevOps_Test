output "load_balancer_ip" {
  description = "Public IPv4 of the application."
  value       = module.load_balancer.ip_address
}

output "app_url" {
  description = "Where to open the app."
  value       = var.domain != "" ? "https://${var.domain}" : "http://${module.load_balancer.ip_address}"
}

output "artifact_registry" {
  description = "Prefix to push images to."
  value       = local.registry_url
}

output "static_bucket" {
  value = module.static_bucket.bucket_name
}

output "cloud_sql_connection_name" {
  value = module.cloud_sql.connection_name
}

output "cloud_run_service" {
  value = module.cloud_run.service_name
}
