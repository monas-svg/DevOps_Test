# Prod: no cold starts, HA database, data protected from accidental destroy.
environment          = "prod"
region               = "europe-west1"
static_bucket_name   = "CHANGE-ME-phpapp-prod-static"
db_tier              = "db-custom-2-7680"
db_high_availability = true
min_instances        = 1
max_instances        = 20
protect_data         = true
domain               = "app.example.com"
