# -----------------------------------------------------------------------------
# Input variables
# -----------------------------------------------------------------------------

variable "do_token" {
  description = <<-EOT
    DigitalOcean API token. Leave null to read it from the provider's
    standard environment variables instead (DIGITALOCEAN_TOKEN or DO_TOKEN).
    Prefer the environment variable so the token never lands in state or VCS.
  EOT
  type        = string
  sensitive   = true
  default     = null
}

variable "admin_user" {
  description = "Name of the sudo-capable admin user created on the droplet by cloud-init."
  type        = string
  default     = "deploy"

  validation {
    condition     = can(regex("^[a-z_][a-z0-9_-]{0,31}$", var.admin_user))
    error_message = "admin_user must be a valid lower-case Unix username (e.g. \"deploy\")."
  }
}

variable "admin_authorized_keys" {
  description = "List of SSH public keys injected for the admin user. The first key is also registered as a DigitalOcean SSH key."
  type        = list(string)

  validation {
    condition     = length(var.admin_authorized_keys) > 0
    error_message = "Provide at least one SSH public key in admin_authorized_keys."
  }

  validation {
    condition     = alltrue([for k in var.admin_authorized_keys : can(regex("^(ssh-rsa|ssh-ed25519|ecdsa-sha2-|ssh-dss) ", k))])
    error_message = "Each entry in admin_authorized_keys must look like an OpenSSH public key (e.g. \"ssh-ed25519 AAAA... user@host\")."
  }
}

variable "region" {
  description = "DigitalOcean region slug where the droplet is created."
  type        = string
  default     = "blr1"

  validation {
    condition     = length(var.region) > 0
    error_message = "region must not be empty."
  }
}

variable "droplet_size" {
  description = "DigitalOcean droplet size slug."
  type        = string
  default     = "s1-1vcpu-1gb"
}

variable "droplet_name" {
  description = "Name of the droplet."
  type        = string
  default     = "hardening-toolkit"
}

variable "ssh_key_name" {
  description = "Name registered for the SSH key in the DigitalOcean account."
  type        = string
  default     = "hardening-toolkit-key"
}

variable "enable_firewall" {
  description = "Whether to create a DigitalOcean cloud firewall for the droplet."
  type        = bool
  default     = true
}

variable "allowed_ssh_cidrs" {
  description = <<-EOT
    CIDR blocks allowed to reach SSH (port 22). Defaults to the whole internet
    for convenience during testing — TIGHTEN THIS to your own IP
    (e.g. ["203.0.113.4/32"]) in any real deployment.
  EOT
  type        = list(string)
  default     = ["0.0.0.0/0"]

  validation {
    condition     = alltrue([for c in var.allowed_ssh_cidrs : can(cidrhost(c, 0))])
    error_message = "Each entry in allowed_ssh_cidrs must be a valid CIDR, e.g. \"203.0.113.4/32\"."
  }
}

variable "web_ports" {
  description = "Optional public TCP ports to open to the internet (e.g. [\"80\", \"443\"]). Empty by default."
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Tags applied to the droplet."
  type        = list(string)
  default     = ["hardening", "devops"]
}
