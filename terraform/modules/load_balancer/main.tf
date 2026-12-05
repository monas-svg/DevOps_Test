# Global external Application Load Balancer:
#   /static/*  -> backend bucket (Cloud Storage + Cloud CDN)
#   everything else -> serverless NEG -> Cloud Run
# HTTPS (Google-managed cert + HTTP->HTTPS redirect) is switched on when var.domain is set.
# Docs: https://cloud.google.com/load-balancing/docs/https/setting-up-https-serverless

locals {
  https_enabled = var.domain != ""
}

# Reserved so the IP survives a rebuild of the LB (DNS records keep working).
resource "google_compute_global_address" "this" {
  project = var.project_id
  name    = "${var.name_prefix}-ip"
}

resource "google_compute_region_network_endpoint_group" "run" {
  project               = var.project_id
  name                  = "${var.name_prefix}-neg"
  region                = var.region
  network_endpoint_type = "SERVERLESS"

  cloud_run {
    service = var.cloud_run_service_name
  }
}

resource "google_compute_backend_service" "app" {
  project               = var.project_id
  name                  = "${var.name_prefix}-app"
  protocol              = "HTTP"
  load_balancing_scheme = "EXTERNAL_MANAGED"

  backend {
    group = google_compute_region_network_endpoint_group.run.id
  }

  log_config {
    enable      = true
    sample_rate = 1.0
  }
}

resource "google_compute_backend_bucket" "static" {
  project     = var.project_id
  name        = "${var.name_prefix}-static"
  bucket_name = var.static_bucket_name
  enable_cdn  = true

  cdn_policy {
    cache_mode        = "CACHE_ALL_STATIC"
    default_ttl       = 3600
    max_ttl           = 86400
    client_ttl        = 3600
    negative_caching  = true
    serve_while_stale = 86400
  }
}

# Object keys in the bucket are 'static/<file>' so the URL path maps 1:1 to the object
# and we need no URL rewrite.
resource "google_compute_url_map" "this" {
  project         = var.project_id
  name            = "${var.name_prefix}-urlmap"
  default_service = google_compute_backend_service.app.id

  host_rule {
    hosts        = ["*"]
    path_matcher = "main"
  }

  path_matcher {
    name            = "main"
    default_service = google_compute_backend_service.app.id

    path_rule {
      paths   = ["/static/*"]
      service = google_compute_backend_bucket.static.id
    }
  }
}

# ---- HTTPS branch (only with a domain) ----
resource "google_compute_managed_ssl_certificate" "this" {
  count   = local.https_enabled ? 1 : 0
  project = var.project_id
  name    = "${var.name_prefix}-cert"

  managed {
    domains = [var.domain]
  }
}

resource "google_compute_target_https_proxy" "this" {
  count            = local.https_enabled ? 1 : 0
  project          = var.project_id
  name             = "${var.name_prefix}-https-proxy"
  url_map          = google_compute_url_map.this.id
  ssl_certificates = [google_compute_managed_ssl_certificate.this[0].id]
}

resource "google_compute_global_forwarding_rule" "https" {
  count                 = local.https_enabled ? 1 : 0
  project               = var.project_id
  name                  = "${var.name_prefix}-https"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  ip_address            = google_compute_global_address.this.id
  port_range            = "443"
  target                = google_compute_target_https_proxy.this[0].id
}

# ---- HTTP branch: redirect when HTTPS exists, plain serving otherwise ----
resource "google_compute_url_map" "redirect" {
  count   = local.https_enabled ? 1 : 0
  project = var.project_id
  name    = "${var.name_prefix}-redirect"

  default_url_redirect {
    https_redirect         = true
    redirect_response_code = "MOVED_PERMANENTLY_DEFAULT"
    strip_query            = false
  }
}

resource "google_compute_target_http_proxy" "this" {
  project = var.project_id
  name    = "${var.name_prefix}-http-proxy"
  url_map = local.https_enabled ? google_compute_url_map.redirect[0].id : google_compute_url_map.this.id
}

resource "google_compute_global_forwarding_rule" "http" {
  project               = var.project_id
  name                  = "${var.name_prefix}-http"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  ip_address            = google_compute_global_address.this.id
  port_range            = "80"
  target                = google_compute_target_http_proxy.this.id
}
