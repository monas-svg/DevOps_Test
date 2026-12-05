output "ip_address" {
  description = "The real public IPv4 of the application (anycast, global)."
  value       = google_compute_global_address.this.address
}

output "ip_address_name" {
  description = "Name of the reserved address, used by scripts/get-service-ip.sh."
  value       = google_compute_global_address.this.name
}

output "https_enabled" {
  value = local.https_enabled
}
