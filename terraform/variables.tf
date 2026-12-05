# ---------- identity of the deployment ----------
variable "project_id" {
  description = "GCP project id. Created by this config only when create_project = true."
  type        = string
}

variable "region" {
  description = "Region for Cloud Run, Cloud SQL and the serverless NEG."
  type        = string
  default     = "europe-west1"
}

variable "environment" {
  description = "dev | staging | prod. Drives naming and sizing."
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod."
  }
}

variable "app_name" {
  description = "Short application name, used as prefix for every resource."
  type        = string
  default     = "phpapp"
}

# ---------- optional project creation ----------
variable "create_project" {
  description = "Create the GCP project. Leave false if the project already exists (most common)."
  type        = bool
  default     = false
}

variable "billing_account" {
  description = "Billing account id, required only when create_project = true."
  type        = string
  default     = null
}

variable "org_id" {
  description = "Organization id for the new project (optional)."
  type        = string
  default     = null
}

# ---------- environment specific settings ----------
variable "db_name" {
  type    = string
  default = "app"
}

variable "db_user" {
  type    = string
  default = "app"
}

variable "db_tier" {
  description = "Cloud SQL tier."
  type        = string
  default     = "db-f1-micro"
}

variable "db_high_availability" {
  type    = bool
  default = false
}

variable "static_bucket_name" {
  description = "Globally unique name for the static files bucket."
  type        = string
}

variable "bucket_location" {
  type    = string
  default = "EU"
}

variable "min_instances" {
  type    = number
  default = 0
}

variable "max_instances" {
  type    = number
  default = 5
}

variable "domain" {
  description = "Domain for the HTTPS certificate. Empty keeps the LB on plain HTTP."
  type        = string
  default     = ""
}

variable "image_tag" {
  description = "Tag of the php and nginx images to run. CI passes the git sha."
  type        = string
  default     = "latest"
}

variable "protect_data" {
  description = "Deletion protection on Cloud SQL + Cloud Run, bucket not force-destroyable. true for prod."
  type        = bool
  default     = true
}
