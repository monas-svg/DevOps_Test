output "instance_name" {
  value = google_sql_database_instance.this.name
}

output "connection_name" {
  description = "project:region:instance, the value Cloud Run needs to mount the socket."
  value       = google_sql_database_instance.this.connection_name
}

output "database_name" {
  value = google_sql_database.app.name
}

output "database_user" {
  value = google_sql_user.app.name
}

output "password_secret_id" {
  description = "Secret Manager secret holding the app user password."
  value       = google_secret_manager_secret.db_password.secret_id
}
