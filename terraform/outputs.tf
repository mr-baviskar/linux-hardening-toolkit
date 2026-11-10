# -----------------------------------------------------------------------------
# Outputs
# -----------------------------------------------------------------------------

output "droplet_ipv4" {
  description = "Public IPv4 address of the droplet."
  value       = digitalocean_droplet.this.ipv4_address
}

output "droplet_name" {
  description = "Name of the droplet."
  value       = digitalocean_droplet.this.name
}

output "ssh_command" {
  description = "Example SSH command to reach the droplet as the admin user."
  value       = "ssh ${var.admin_user}@${digitalocean_droplet.this.ipv4_address}"
}
