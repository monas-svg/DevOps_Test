variable "project_id" {
  type = string
}

variable "bucket_name" {
  description = "Globally unique bucket name."
  type        = string
}

variable "location" {
  description = "Bucket location: a region (europe-west1) or a multi-region (EU)."
  type        = string
}

variable "public_read" {
  description = "Grant allUsers objectViewer. Needed for the load balancer backend bucket."
  type        = bool
  default     = true
}

variable "force_destroy" {
  description = "Allow terraform to delete a non-empty bucket. Only for dev."
  type        = bool
  default     = false
}

variable "cors_origins" {
  type    = list(string)
  default = ["*"]
}

variable "labels" {
  type    = map(string)
  default = {}
}
