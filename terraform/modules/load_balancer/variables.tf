variable "project_id" {
  type = string
}

variable "region" {
  description = "Region of the Cloud Run service the serverless NEG points to."
  type        = string
}

variable "name_prefix" {
  type = string
}

variable "cloud_run_service_name" {
  type = string
}

variable "static_bucket_name" {
  type = string
}

variable "domain" {
  description = "Public domain for the managed certificate. Empty = HTTP only on the raw IP (fine for a test)."
  type        = string
  default     = ""
}
