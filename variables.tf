variable "project_id" {
  type        = string
  description = "ID of a Google Cloud Project"
}

################################################################################
## Compute
################################################################################

variable "compute_network" {
  type = string
}

variable "compute_subnetwork" {
  type = string
}

variable "compute_region" {
  type = string
}

variable "compute_instance_availability_zones" {
  type        = list(string)
  default     = []
  description = "List of zones in the region defined in `compute_region` where replicas should be deployed. Empty list means that all available zones will be used."
}

variable "compute_instance_replicas" {
  type        = number
  default     = null
  description = "The number of Gateway instances to deploy when using token (legacy). Defaults to 3. Must not be set when using tokens, where the number of instances is the length of the token list."
}

variable "instance_type" {
  type        = string
  default     = null
  description = "The machine type of the Gateway instances, for example n1-standard-1."
}

variable "compute_instance_type" {
  type        = string
  default     = null
  description = "Deprecated: use instance_type."
}

variable "compute_instance_architecture" {
  type        = string
  default     = "amd64"
  description = "The architecture of the compute instance (amd64 or arm64)"

  validation {
    condition     = contains(["amd64", "arm64"], var.compute_instance_architecture)
    error_message = "Architecture must be either 'amd64' or 'arm64'."
  }
}

variable "compute_image_family" {
  type        = string
  default     = "ubuntu-2604-lts"
  description = "Ubuntu image family in the ubuntu-os-cloud project, without the architecture suffix (e.g. ubuntu-2404-lts to stay on 24.04). The architecture from compute_instance_architecture is appended."

  validation {
    condition     = !can(regex("-(amd64|arm64)$", var.compute_image_family))
    error_message = "Leave the architecture suffix off compute_image_family; it is added from compute_instance_architecture."
  }
}

variable "compute_provision_public_ipv4_address" {
  type        = bool
  default     = true
  description = "Whether to provision public IPv4 address for the instances."
}

variable "compute_provision_public_ipv6_address" {
  type        = bool
  default     = true
  description = "Whether to provision public IPv4 address for the instances."
}

variable "swap_size_gb" {
  type        = number
  default     = 0
  description = "Size of the swap partition in GB. Default is 0, or disabled."
}

variable "queue_count" {
  type        = number
  default     = 2
  description = "Number of max RX / TX queues to assign to the NIC."

  validation {
    condition     = var.queue_count >= 2
    error_message = "queue_count must be greater than or equal to 2."
  }

  validation {
    condition     = var.queue_count % 2 == 0
    error_message = "queue_count must be an even number."
  }

  validation {
    condition     = var.queue_count <= 16
    error_message = "queue_count must be less than or equal to 16."
  }
}

################################################################################
## Observability
################################################################################

variable "log_level" {
  type        = string
  default     = null
  description = "Sets RUST_LOG environment variable which applications should use to configure Rust Logger. Default: 'info'."
}

variable "observability_log_level" {
  type        = string
  default     = null
  description = "Deprecated: use log_level."
}

variable "log_format" {
  type        = string
  default     = null
  description = "Sets the log output format. Possible values are 'human' and 'json'. Default: 'human'."

  validation {
    condition     = var.log_format == null ? true : contains(["human", "json"], var.log_format)
    error_message = "Log format must be either 'human' or 'json'."
  }
}

variable "observability_log_format" {
  type        = string
  default     = null
  description = "Deprecated: use log_format."

  validation {
    condition     = var.observability_log_format == null ? true : contains(["human", "json"], var.observability_log_format)
    error_message = "Log format must be either 'human' or 'json'."
  }
}

variable "observability_enable_flow_logs" {
  type     = bool
  nullable = false
  default  = false

  description = "Sets FIREZONE_FLOW_LOGS=true for the Gateway when enabled. Default: false."
}

################################################################################
## Regional Instance Group
################################################################################

variable "name" {
  type     = string
  nullable = true
  default  = "gateway"

  description = "Name of the application."
}

variable "labels" {
  type     = map(string)
  nullable = false
  default  = {}

  description = "Labels to add to all created by this module resources."
}

variable "max_unavailable_fixed" {
  type    = number
  default = null

  description = "Maximum number of instances that can be unavailable during updates. Defaults to 0 with firezone_tokens, so the old instance stays until its replacement is healthy, and to max(1, number of zones) with firezone_token."
}

variable "max_surge_fixed" {
  description = "Max extra instances during updates. Must be >= 1 if max_unavailable is 0."
  type        = number
  default     = null

  validation {
    condition     = var.max_surge_fixed == null ? true : var.max_surge_fixed >= 1
    error_message = "max_surge_fixed must be at least 1 to allow rolling updates."
  }
}

################################################################################
## Firezone Gateway
################################################################################

variable "firezone_token" {
  type        = string
  description = "A multi-owner Firezone token shared by all Gateway instances (legacy). New deployments should use firezone_tokens instead. Mutually exclusive with firezone_tokens."
  default     = null
  sensitive   = true
}

variable "token" {
  type        = string
  description = "Deprecated: use firezone_token."
  default     = null
  sensitive   = true
}

variable "firezone_tokens" {
  type        = list(string)
  description = "A list of single-owner Firezone tokens, one per Gateway instance. Each token can only be used by one connected Gateway at a time. The number of Gateway instances deployed is the length of this list. Mutually exclusive with firezone_token."
  default     = null
  sensitive   = true
}

variable "tokens" {
  type        = list(string)
  description = "Deprecated: use firezone_tokens."
  default     = null
  sensitive   = true
}

variable "firezone_apt_distribution" {
  description = "The Firezone APT repository distribution to install the Gateway from: \"stable\" for released versions, or \"preview\" for builds that are not released yet. Changing it rolls the instance groups."
  type        = string
  nullable    = false
  default     = "stable"

  validation {
    condition     = contains(["stable", "preview"], var.firezone_apt_distribution)
    error_message = "firezone_apt_distribution must be \"stable\" or \"preview\"."
  }
}

variable "firezone_api_url" {
  type        = string
  default     = null
  description = "URL of the control plane endpoint. Default: 'wss://api.firezone.dev'."
}

variable "api_url" {
  type        = string
  default     = null
  description = "Deprecated: use firezone_api_url."
}

variable "firezone_version" {
  type        = string
  default     = null
  description = "The Gateway version to install from the Firezone APT repository, or \"latest\". Changing it rolls the instance groups. Default: 'latest'."

  validation {
    condition     = var.firezone_version == null ? true : var.firezone_version == "latest" || can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+$", var.firezone_version))
    error_message = "firezone_version must be \"latest\" or a version such as \"1.6.5\"."
  }
}

variable "vsn" {
  type        = string
  default     = null
  description = "Deprecated: use firezone_version."

  validation {
    condition     = var.vsn == null ? true : var.vsn == "latest" || can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+$", var.vsn))
    error_message = "vsn must be \"latest\" or a version such as \"1.6.5\"."
  }
}

variable "additional_startup_commands" {
  type        = list(string)
  nullable    = false
  default     = []
  description = "Additional shell commands to run at the end of cloud-init `runcmd`. Each list item is rendered as a separate shell block."

  validation {
    condition     = alltrue([for command in var.additional_startup_commands : trimspace(command) != ""])
    error_message = "additional_startup_commands cannot contain empty commands."
  }
}

variable "health_check" {
  type = object({
    name     = string
    protocol = string
    port     = number

    initial_delay_sec   = number
    check_interval_sec  = optional(number)
    timeout_sec         = optional(number)
    healthy_threshold   = optional(number)
    unhealthy_threshold = optional(number)

    http_health_check = optional(object({
      host         = optional(string)
      request_path = optional(string)
      port         = optional(string)
      response     = optional(string)
    }))
  })

  nullable = false

  default = {
    name     = "health"
    protocol = "TCP"
    port     = 8080

    initial_delay_sec = 100

    check_interval_sec  = 15
    timeout_sec         = 10
    healthy_threshold   = 1
    unhealthy_threshold = 3

    http_health_check = {
      request_path = "/healthz"
    }
  }

  description = "Health check which will be used for auto healing policy."
}

variable "auto_upgrade_schedule" {
  description = "When to upgrade the Gateway package from the Firezone APT repository in place, as a systemd OnCalendar expression such as \"minutely\", \"hourly\" or \"*-*-* 03:00:00\". Requires firezone_version = \"latest\". The Gateway is not upgraded in place when this is null. Changing it rolls the instance groups."
  type        = string
  default     = null

  validation {
    condition     = var.auto_upgrade_schedule == null ? true : can(regex("^[^\\n'\"]+$", var.auto_upgrade_schedule))
    error_message = "auto_upgrade_schedule must be a single-line systemd OnCalendar expression without quotes."
  }
}

variable "firezone_no_telemetry" {
  description = "Sets FIREZONE_NO_TELEMETRY=true, which turns off the Gateway's crash reporting."
  nullable    = false
  type        = bool
  default     = false
}

variable "rust_backtrace" {
  description = "Sets RUST_BACKTRACE for the Gateway process: \"0\", \"1\" or \"full\". Unset by default."
  type        = string
  default     = null

  validation {
    condition     = var.rust_backtrace == null ? true : contains(["0", "1", "full"], var.rust_backtrace)
    error_message = "rust_backtrace must be \"0\", \"1\" or \"full\"."
  }
}
