# -----------------------------------------------------------------------------
# DigitalOcean provider
#
# When var.do_token is null the provider falls back to the standard
# environment variables (DIGITALOCEAN_TOKEN / DO_TOKEN), so no secret needs to
# be stored in code or tfvars.
# -----------------------------------------------------------------------------

provider "digitalocean" {
  token = var.do_token
}

# -----------------------------------------------------------------------------
# SSH key registered in the DigitalOcean account (from the first public key).
# -----------------------------------------------------------------------------

resource "digitalocean_ssh_key" "admin" {
  name       = var.ssh_key_name
  public_key = var.admin_authorized_keys[0]
}

# -----------------------------------------------------------------------------
# The droplet: Ubuntu 22.04, bootstrapped by cloud-init.
#
# cloud-init only creates the admin user, injects SSH keys and installs a
# minimal baseline; the Ansible playbook (in ../ansible) performs the actual
# host hardening afterwards.
# -----------------------------------------------------------------------------

resource "digitalocean_droplet" "this" {
  name   = var.droplet_name
  image  = "ubuntu-22-04-x64"
  region = var.region
  size   = var.droplet_size

  ssh_keys = [digitalocean_ssh_key.admin.id]
  tags     = var.tags

  user_data = templatefile("${path.module}/cloud-init.yaml.tpl", {
    admin_user      = var.admin_user
    ssh_public_keys = var.admin_authorized_keys
  })
}

# -----------------------------------------------------------------------------
# Cloud firewall (optional)
#
# Inbound: SSH from allowed_ssh_cidrs only, optional public web ports, and ICMP.
# Outbound: everything allowed.
# -----------------------------------------------------------------------------

resource "digitalocean_firewall" "this" {
  count = var.enable_firewall ? 1 : 0

  name        = "${var.droplet_name}-fw"
  droplet_ids = [digitalocean_droplet.this.id]

  # SSH — restrict to the allowed CIDR blocks (see allowed_ssh_cidrs).
  inbound_rule {
    protocol         = "tcp"
    port_range       = "22"
    source_addresses = var.allowed_ssh_cidrs
  }

  # Optional public web ports (e.g. ["80", "443"]); empty by default.
  dynamic "inbound_rule" {
    for_each = var.web_ports
    content {
      protocol         = "tcp"
      port_range       = inbound_rule.value
      source_addresses = ["0.0.0.0/0", "::/0"]
    }
  }

  # ICMP (ping) for basic reachability diagnostics.
  inbound_rule {
    protocol         = "icmp"
    source_addresses = ["0.0.0.0/0", "::/0"]
  }

  # Permit all outbound traffic (updates, package installs, etc.).
  outbound_rule {
    protocol              = "tcp"
    port_range            = "1-65535"
    destination_addresses = ["0.0.0.0/0", "::/0"]
  }

  outbound_rule {
    protocol              = "udp"
    port_range            = "1-65535"
    destination_addresses = ["0.0.0.0/0", "::/0"]
  }

  outbound_rule {
    protocol              = "icmp"
    destination_addresses = ["0.0.0.0/0", "::/0"]
  }
}
