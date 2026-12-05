variable "project_id" {
  description = "GCP project that owns the instance."
  type        = string
}

variable "region" {
  description = "Region of the instance (keep it identical to Cloud Run to avoid cross-region latency)."
  type        = string
}

variable "name_prefix" {
  description = "Prefix for all resource names, e.g. 'phpapp-dev'."
  type        = string
}

variable "database_name" {
  description = "Name of the application database."
  type        = string
}

variable "database_user" {
  description = "Application database user."
  type        = string
}

variable "database_version" {
  description = "MySQL engine version."
  type        = string
  default     = "MYSQL_8_0"
}

variable "tier" {
  description = "Machine tier. db-f1-micro is fine for dev, use a db-custom-* tier in prod."
  type        = string
  default     = "db-f1-micro"
}

variable "disk_size_gb" {
  description = "Initial disk size (it autoresizes)."
  type        = number
  default     = 10
}

variable "high_availability" {
  description = "REGIONAL (HA, standby in another zone) when true, ZONAL otherwise."
  type        = bool
  default     = false
}

variable "backup_retention_count" {
  description = "Number of automated backups to keep."
  type        = number
  default     = 7
}

variable "deletion_protection" {
  description = "Block terraform destroy and console deletion. Must be true in prod."
  type        = bool
  default     = true
}

variable "labels" {
  description = "Labels applied to supported resources."
  type        = map(string)
  default     = {}
}
