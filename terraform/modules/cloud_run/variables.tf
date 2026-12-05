variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "name_prefix" {
  description = "Also used as the Cloud Run service name."
  type        = string
}

variable "environment" {
  description = "Value exposed to the app as APP_ENV."
  type        = string
}

variable "nginx_image" {
  description = "Full Artifact Registry reference of the nginx image, tag included."
  type        = string
}

variable "php_image" {
  description = "Full Artifact Registry reference of the php-fpm image, tag included."
  type        = string
}

variable "cloudsql_connection_name" {
  description = "project:region:instance of the Cloud SQL instance."
  type        = string
}

variable "db_name" {
  type = string
}

variable "db_user" {
  type = string
}

variable "db_password_secret_id" {
  description = "Secret Manager secret id (not the value) holding the DB password."
  type        = string
}

variable "min_instances" {
  description = "0 = scale to zero (cheap, cold starts). Use >=1 in prod."
  type        = number
  default     = 0
}

variable "max_instances" {
  description = "Hard cap, also protects Cloud SQL from a connection storm."
  type        = number
  default     = 5
}

variable "deletion_protection" {
  type    = bool
  default = false
}

variable "labels" {
  type    = map(string)
  default = {}
}
