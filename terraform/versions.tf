# -----------------------------------------------------------------------------
# Provider & Terraform version constraints
#
# Only the DigitalOcean provider is required. `templatefile()` (used for
# cloud-init) is a Terraform built-in function, so no `template`/`random`
# provider is needed here.
# -----------------------------------------------------------------------------

terraform {
  required_version = ">= 1.5"

  required_providers {
    digitalocean = {
      source  = "digitalocean/digitalocean"
      version = "~> 2.0"
    }
  }
}
