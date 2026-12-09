data "google_compute_zones" "in_region" {
  project = var.project_id
  region  = var.compute_region

  # On a new project the read waits until apply has enabled Compute Engine.
  depends_on = [google_project_service.compute]

  # Checked here, outside any count, so an empty token list can't skip them.
  lifecycle {
    precondition {
      condition = alltrue([
        var.firezone_token == null || var.token == null,
        var.firezone_tokens == null || var.tokens == null,
        var.firezone_version == null || var.vsn == null,
        var.firezone_api_url == null || var.api_url == null,
        var.log_level == null || var.observability_log_level == null,
        var.log_format == null || var.observability_log_format == null,
        var.instance_type == null || var.compute_instance_type == null,
      ])
      error_message = "Set each input by one name only: firezone_token, firezone_tokens, firezone_version, firezone_api_url, log_level, log_format and instance_type replace token, tokens, vsn, api_url, observability_log_level, observability_log_format and compute_instance_type."
    }

    precondition {
      condition     = local.instance_type != null
      error_message = "instance_type must be set."
    }

    precondition {
      condition     = (local.firezone_token != null) != (local.firezone_tokens != null)
      error_message = "Exactly one of firezone_token (multi-owner, legacy) or firezone_tokens (single-owner, one per instance) must be set."
    }

    precondition {
      condition     = var.auto_upgrade_schedule == null || local.firezone_version == "latest"
      error_message = "auto_upgrade_schedule keeps the Gateway on the newest version, so firezone_version must be \"latest\" when it is set."
    }

    precondition {
      condition     = local.firezone_tokens == null || var.compute_instance_replicas == null
      error_message = "compute_instance_replicas cannot be set when firezone_tokens is used; the number of instances is determined by the length of the token list."
    }
  }
}

locals {
  labels = merge({
    managed_by  = "terraform"
    application = "firezone-gateway"
  }, var.labels)

  network_tags = [
    "firezone-gateways-${var.name}"
  ]

  google_health_check_ip_ranges = [
    "130.211.0.0/22",
    "35.191.0.0/16",
  ]

  compute_region_zones = length(var.compute_instance_availability_zones) == 0 ? data.google_compute_zones.in_region.names : var.compute_instance_availability_zones

  # The AWS and Azure module input names, falling back to this module's original names.
  firezone_token   = var.firezone_token != null ? var.firezone_token : var.token
  firezone_tokens  = var.firezone_tokens != null ? var.firezone_tokens : var.tokens
  firezone_version = var.firezone_version != null ? var.firezone_version : var.vsn != null ? var.vsn : "latest"
  firezone_api_url = var.firezone_api_url != null ? var.firezone_api_url : var.api_url != null ? var.api_url : "wss://api.firezone.dev"
  log_level        = var.log_level != null ? var.log_level : var.observability_log_level != null ? var.observability_log_level : "info"
  log_format       = var.log_format != null ? var.log_format : var.observability_log_format != null ? var.observability_log_format : "human"
  instance_type    = var.instance_type != null ? var.instance_type : var.compute_instance_type

  # In single-owner mode one instance group is deployed per token, each with a
  # single instance; in legacy multi-owner mode a single instance group runs
  # var.compute_instance_replicas (default 3) instances sharing one token.
  tokens             = local.firezone_tokens != null ? local.firezone_tokens : [local.firezone_token]
  replicas_per_group = local.firezone_tokens != null ? 1 : coalesce(var.compute_instance_replicas, 3)
}

moved {
  from = google_compute_instance_template.application
  to   = google_compute_instance_template.application[0]
}

moved {
  from = google_compute_region_instance_group_manager.application
  to   = google_compute_region_instance_group_manager.application[0]
}

# Fetch most recent Ubuntu image based on architecture
data "google_compute_image" "ubuntu" {
  family  = "${var.compute_image_family}-${var.compute_instance_architecture}"
  project = "ubuntu-os-cloud"
}

# Deploy app
resource "google_compute_instance_template" "application" {
  count = length(local.tokens)

  project = var.project_id

  name_prefix = local.firezone_tokens != null ? "${var.name}-${count.index}-" : "${var.name}-"

  description = "This template is used to create ${var.name} Firezone Gateway instances."

  machine_type = local.instance_type

  can_ip_forward = true

  tags = local.network_tags

  labels = merge({
    container-vm = data.google_compute_image.ubuntu.name
    version      = replace(local.firezone_version, ".", "-")
  }, local.labels)

  scheduling {
    automatic_restart   = true
    on_host_maintenance = "MIGRATE"
    provisioning_model  = "STANDARD"
  }

  reservation_affinity {
    type = "ANY_RESERVATION"
  }

  disk {
    source_image           = data.google_compute_image.ubuntu.self_link
    auto_delete            = true
    boot                   = true
    labels                 = {}
    provisioned_throughput = 0
    resource_manager_tags  = {}
    resource_policies      = []
  }

  network_interface {
    subnetwork  = var.compute_subnetwork
    nic_type    = "GVNIC"
    queue_count = var.queue_count
    stack_type  = "IPV4_IPV6"

    dynamic "ipv6_access_config" {
      for_each = var.compute_provision_public_ipv6_address == true ? [true] : []

      content {
        network_tier = "PREMIUM"
        # Ephemeral IP address
      }
    }

    dynamic "access_config" {
      for_each = var.compute_provision_public_ipv4_address == true ? [true] : []

      content {
        network_tier = "PREMIUM"
        # Ephemeral IP address
      }
    }
  }

  service_account {
    email = google_service_account.application.email

    scopes = [
      # Those are default scopes
      "https://www.googleapis.com/auth/devstorage.read_only",
      "https://www.googleapis.com/auth/logging.write",
      "https://www.googleapis.com/auth/monitoring.write",
      "https://www.googleapis.com/auth/service.management.readonly",
      "https://www.googleapis.com/auth/servicecontrol",
      "https://www.googleapis.com/auth/trace.append",
    ]
  }

  shielded_instance_config {
    enable_integrity_monitoring = true
    enable_secure_boot          = false
    enable_vtpm                 = true
  }

  metadata = {
    user-data = templatefile("${path.module}/templates/cloud-init.yaml", {
      otlp_grpc_endpoint             = "127.0.0.1:4317"
      observability_log_level        = local.log_level
      observability_log_format       = local.log_format
      observability_enable_flow_logs = var.observability_enable_flow_logs
      no_telemetry                   = var.firezone_no_telemetry
      rust_backtrace                 = var.rust_backtrace
      otel_resource_attributes       = "cloud.provider=gcp,cloud.region=${var.compute_region}"
      additional_startup_commands    = [for command in var.additional_startup_commands : join("\n", [for line in split("\n", trimspace(replace(command, "\r\n", "\n"))) : "    ${line}"])]

      firezone_package = local.firezone_version == "latest" ? "firezone-gateway" : "firezone-gateway=${local.firezone_version}"
      firezone_token   = local.tokens[count.index]
      firezone_api_url = local.firezone_api_url

      firezone_apt_distribution = var.firezone_apt_distribution
      auto_upgrade_schedule     = var.auto_upgrade_schedule
      swap_size_gb              = var.swap_size_gb
    })

    google-logging-enabled       = "true"
    google-logging-use-fluentbit = "true"

    # Report health-related metrics to Cloud Monitoring
    google-monitoring-enabled = "true"
  }

  depends_on = [
    google_project_service.compute,
    google_project_service.pubsub,
    google_project_service.bigquery,
    google_project_service.container,
    google_project_service.stackdriver,
    google_project_service.logging,
    google_project_service.monitoring,
    google_project_service.cloudprofiler,
    google_project_service.cloudtrace,
    google_project_service.servicenetworking,
    google_project_iam_member.artifacts,
    google_project_iam_member.logs,
    google_project_iam_member.errors,
    google_project_iam_member.metrics,
    google_project_iam_member.service_management,
    google_project_iam_member.cloudtrace,
  ]

  lifecycle {
    create_before_destroy = true
  }
}

# Create health check
resource "google_compute_health_check" "port" {
  project = var.project_id

  name = "${var.name}-${var.health_check.name}"

  check_interval_sec  = var.health_check.check_interval_sec != null ? var.health_check.check_interval_sec : 5
  timeout_sec         = var.health_check.timeout_sec != null ? var.health_check.timeout_sec : 5
  healthy_threshold   = var.health_check.healthy_threshold != null ? var.health_check.healthy_threshold : 2
  unhealthy_threshold = var.health_check.unhealthy_threshold != null ? var.health_check.unhealthy_threshold : 2

  log_config {
    enable = false
  }

  http_health_check {
    port = var.health_check.port

    host         = var.health_check.http_health_check.host
    request_path = var.health_check.http_health_check.request_path
    response     = var.health_check.http_health_check.response
  }

  lifecycle {
    create_before_destroy = true
  }

  depends_on = [google_project_service.compute]
}

# Use template to deploy zonal instance group
resource "google_compute_region_instance_group_manager" "application" {
  count = length(local.tokens)

  project = var.project_id

  name = local.firezone_tokens != null ? "${var.name}-${count.index}-${var.compute_region}" : "${var.name}-${var.compute_region}"

  base_instance_name = local.firezone_tokens != null ? "${var.name}-${count.index}" : var.name

  region                    = var.compute_region
  distribution_policy_zones = local.compute_region_zones

  target_size = local.replicas_per_group

  wait_for_instances        = true
  wait_for_instances_status = "STABLE"

  version {
    name              = local.firezone_version
    instance_template = google_compute_instance_template.application[count.index].self_link
  }

  auto_healing_policies {
    initial_delay_sec = var.health_check.initial_delay_sec

    health_check = google_compute_health_check.port.self_link
  }

  update_policy {
    type           = "PROACTIVE"
    minimal_action = "REPLACE"

    # With single-owner tokens each group has one instance, so keep the old
    # Gateway until its replacement is healthy. The portal lets the newest
    # connection with a token win, so the new Gateway takes over at once.
    max_unavailable_fixed = coalesce(var.max_unavailable_fixed, local.firezone_tokens != null ? 0 : max(1, length(local.compute_region_zones)))
    max_surge_fixed       = coalesce(var.max_surge_fixed, max(1, local.replicas_per_group - 1) + length(local.compute_region_zones))
  }

  timeouts {
    create = "30m"
    update = "30m"
    delete = "20m"
  }

  depends_on = [
    google_compute_instance_template.application
  ]
}

## Open HTTP port for the health checks
resource "google_compute_firewall" "http-health-checks" {
  project = var.project_id

  name    = "${var.name}-healthcheck"
  network = var.compute_network

  source_ranges = local.google_health_check_ip_ranges
  target_tags   = local.network_tags

  allow {
    protocol = var.health_check.protocol
    ports    = [var.health_check.port]
  }

  depends_on = [google_project_service.compute]
}
