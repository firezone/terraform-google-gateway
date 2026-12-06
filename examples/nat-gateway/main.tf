provider "google" {
  project = var.project_id
  region  = var.region
}

resource "google_project_service" "compute-api" {
  project = var.project_id
  service = "compute.googleapis.com"
}

resource "google_service_account" "firezone" {
  account_id  = "firezone-gateway"
  description = "Service account for gateway Firezone Gateway instances."
}

module "gateways" {
  source = "firezone/gateway/google"

  project_id = var.project_id

  compute_network    = google_compute_network.firezone.id
  compute_subnetwork = google_compute_subnetwork.firezone.id

  instance_type  = var.machine_type
  compute_region = var.region

  # Since we are behind a NAT gateway, we don't need public IP addresses
  # to be automatically provisioned for the instances
  compute_provision_public_ipv6_address = false
  compute_provision_public_ipv4_address = false

  log_level                      = var.log_level
  observability_enable_flow_logs = var.enable_flow_logs

  additional_startup_commands = var.additional_startup_commands

  # Pin the Gateway version. Changing it rolls the instance groups.
  firezone_version = "latest"

  # Single-owner tokens, one per Gateway instance (bound to one connected
  # Gateway at a time). One Gateway instance is deployed per token.
  firezone_tokens = var.tokens

  # Legacy: multi-owner tokens share one token across the cluster. Only use
  # this for existing deployments; set it instead of firezone_tokens and set
  # compute_instance_replicas to the desired number of instances.
  # firezone_token            = "<YOUR TOKEN HERE>"
  # compute_instance_replicas = 3

  depends_on = [google_project_service.compute-api]
}
