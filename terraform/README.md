# Terraform — DigitalOcean Droplet for the Hardening Toolkit

Infrastructure-as-Code for the **Linux Server Hardening & Automation Toolkit**.

This module provisions an **Ubuntu 22.04** VPS on **DigitalOcean**, injects an
SSH key, and uses **cloud-init** to create a hardened admin user. It is the
first half of the standard DevOps flow:

```
Terraform  →  provisions the infrastructure (this directory)
Ansible    →  configures the host (../ansible)
```

cloud-init only bootstraps a login and a minimal baseline (admin user, SSH
keys, `ufw` + `fail2ban` installed). The full hardening is applied afterwards
by the Ansible playbook.

## Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/install) `>= 1.5`
- A **DigitalOcean** account and a personal access token with write scope
- An SSH key pair on your machine (`ssh-keygen -t ed25519`); use the
  **public** key (`.pub`) in `admin_authorized_keys`

## Provide the DigitalOcean token

**Recommended** — export it as an environment variable so it never lands in a
file, state or VCS:

```bash
export DIGITALOCEAN_TOKEN="dop_v1_xxxxxxxxxxxxxxxx"   # or DO_TOKEN
```

Alternatively set `do_token` in `terraform.tfvars` (not recommended).

## Usage

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # edit values (key, region, CIDRs)
```

```bash
terraform init      # download the DigitalOcean provider
terraform plan      # preview the changes
terraform apply     # create the droplet, SSH key and firewall
```

Then configure the host with the Ansible playbook (sibling directory):

```bash
# from /workspace
cd ansible
ansible-playbook -i "<droplet_ip>," playbook.yml -u deploy
```

(Replace `<droplet_ip>` with the `droplet_ipv4` output. The toolkit itself can
also be run directly from `/workspace` with `sudo ./setup.sh` once you are
logged in.)

## Variables

| Name                     | Type           | Default                                   | Description |
|--------------------------|----------------|-------------------------------------------|-------------|
| `do_token`               | `string`       | `null`                                    | DigitalOcean API token (sensitive). Falls back to `DIGITALOCEAN_TOKEN`/`DO_TOKEN`. |
| `admin_user`             | `string`       | `"deploy"`                                | Sudo-capable admin user created by cloud-init. |
| `admin_authorized_keys`  | `list(string)` | — (required)                              | SSH public key(s) injected for the admin user. |
| `region`                 | `string`       | `"blr1"`                                  | DigitalOcean region slug. |
| `droplet_size`           | `string`       | `"s1-1vcpu-1gb"`                          | Droplet size slug. |
| `droplet_name`           | `string`       | `"hardening-toolkit"`                     | Droplet name. |
| `ssh_key_name`           | `string`       | `"hardening-toolkit-key"`                 | Name registered for the SSH key. |
| `enable_firewall`        | `bool`         | `true`                                    | Create a DigitalOcean cloud firewall. |
| `allowed_ssh_cidrs`      | `list(string)` | `["0.0.0.0/0"]`                           | CIDRs allowed to reach SSH. **Tighten this.** |
| `web_ports`              | `list(string)` | `[]`                                      | Optional public TCP ports (e.g. `["80","443"]`). |
| `tags`                   | `list(string)` | `["hardening", "devops"]`                 | Tags applied to the droplet. |

## Outputs

| Name           | Description |
|----------------|-------------|
| `droplet_ipv4` | Public IPv4 address of the droplet. |
| `droplet_name` | Name of the droplet. |
| `ssh_command`  | Example SSH command (`ssh <admin_user>@<ip>`). |

```bash
terraform output
# ssh_command = "ssh deploy@203.0.113.10"
```

## Destroy

Tear everything down when you are done (this deletes the droplet and its data):

```bash
terraform destroy
```

## Security notes

- **No secrets in code.** The DigitalOcean token is read from the environment
  (`DIGITALOCEAN_TOKEN` / `DO_TOKEN`); `do_token` is marked `sensitive`.
- **Tighten SSH.** `allowed_ssh_cidrs` defaults to `0.0.0.0/0`. Set it to your
  own IP (`203.0.113.4/32`) for anything beyond a throwaway test.
- **cloud-init is bootstrap only.** It creates the admin user and a baseline;
  it does **not** replace the Ansible playbook / `setup.sh` hardening.
- Terraform state may contain sensitive data — it is git-ignored
  (`*.tfstate*`, `*.tfvars`) and should be stored remotely for team use.
