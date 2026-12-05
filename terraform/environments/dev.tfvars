# Dev: cheap, scale-to-zero, easy to destroy.
# project_id comes from TF_VAR_project_id (or -var) so no real id is committed.
environment          = "dev"
region               = "europe-west1"
static_bucket_name   = "CHANGE-ME-phpapp-dev-static" # must be globally unique
db_tier              = "db-f1-micro"
db_high_availability = false
min_instances        = 0
max_instances        = 3
protect_data         = false
domain               = ""
