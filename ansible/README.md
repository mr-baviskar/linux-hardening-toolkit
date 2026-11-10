# Ansible Hardening Toolkit

A parallel, production-quality **Ansible** implementation of the Bash
[Server Hardening Toolkit](../README.md). It performs the same baseline
Ubuntu Server 22.04+ hardening as idempotent roles.

## What it does

Applied in order, each role tagged with its own name:

| # | Role | Effect |
|---|------|--------|
| 1 | `users` | Create the admin user, add to `sudo` (+ extra groups), prepare `~/.ssh` (700) / `authorized_keys` (600), install public keys |
| 2 | `ssh` | Validate + deploy `/etc/ssh/sshd_config.d/99-hardening.conf` (no root login, key-only, `MaxAuthTries 3`, `Port`, `AllowUsers`), restart SSH |
| 3 | `firewall` | UFW deny-incoming / allow-outgoing, rate-limited SSH port, optional 80/443 + extra ports, enable |
| 4 | `fail2ban` | Install Fail2Ban + `[sshd]` jail in `/etc/fail2ban/jail.local` (systemd backend), enable + restart |
| 5 | `auto_updates` | `unattended-upgrades` + `apt-listchanges`, security-only upgrades, no auto-reboot |
| 6 | `logrotate` | Rotate `{{ toolkit_log_dir }}/*.log` (weekly, 8, compress, size 10M) |
| 7 | `backup` | `/usr/local/bin/run-backup.sh` (tar.gz + retention) scheduled by cron |
| 8 | `health_monitor` | `/usr/local/bin/health-monitor.sh` + `health-monitor.service`/`.timer` (CPU/mem/disk/failed logins) |

## Prerequisites

- Ansible **core >= 2.14** on the control machine.
- Target hosts running **Ubuntu Server 22.04+**, reachable over SSH by a user
  that can `become: true` (sudo).
- Install the required collections:

  ```bash
  ansible-galaxy collection install -r requirements.yml
  ```

  (`community.general` for `ufw`, `ansible.posix` for `authorized_key`.)

## Inventory

Copy the example and edit it:

```bash
cp inventory.example inventory
$EDITOR inventory
```

The connection user (`ansible_user`) only needs sudo — it does **not** have to
be the admin user created by the playbook.

## Variables

All tunables live in [`group_vars/all.yml`](group_vars/all.yml); override per
host with `host_vars/` or the inventory. Key values:

| Variable | Default | Description |
|----------|---------|-------------|
| `admin_user` | `deploy` | Admin account to create |
| `admin_groups` | `[sudo]` | Supplementary groups for the admin user |
| `admin_authorized_keys` | `[]` | Public keys to install |
| `ssh_port` | `22` | SSH listen port |
| `ssh_allow_users` | `[admin_user]` | `AllowUsers` list |
| `ufw_allow_http` / `ufw_allow_https` | `false` / `true` | Open 80 / 443 |
| `ufw_extra_ports` | `[]` | Extra TCP ports to open |
| `fail2ban_bantime` / `fail2ban_findtime` / `fail2ban_maxretry` | `2h` / `10m` / `4` | sshd jail tuning |
| `auto_updates_automatic_reboot` | `false` | Allow unattended reboots |
| `backup_dir` / `backup_dirs` / `backup_retention_days` / `backup_cron_hour` | see file | Backup config |
| `health_cpu_threshold` / `health_mem_threshold` / `health_disk_threshold` | `85` | Alert thresholds (%) |
| `health_interval` | `15min` | systemd timer interval |
| `toolkit_log_dir` / `health_log` | `/var/log/server-hardening-toolkit` | Log locations |

> **Always set `admin_authorized_keys`** before turning off password auth, or
> you will be locked out. If you rely on `ufw`/`fail2ban`, keep your current
> SSH session open and test a new connection before closing it.

## Running

```bash
# Install collections once
ansible-galaxy collection install -r requirements.yml

# Syntax check
ansible-playbook -i inventory site.yml --syntax-check

# Dry run (check mode) — no changes made
ansible-playbook -i inventory site.yml --check --diff

# Apply everything
ansible-playbook -i inventory site.yml

# Apply a single role by tag
ansible-playbook -i inventory site.yml --tags ssh
```

Roles are applied in the fixed order users → ssh → firewall → fail2ban →
auto_updates → logrotate → backup → health_monitor. Every role carries a tag
matching its name, so `--tags <role>` runs just that role.

## Testing (molecule)

An optional docker-driver scenario lives in `molecule/default/`:

```bash
pip install molecule molecule-docker
cd ansible
molecule test        # create -> prepare -> converge -> verify -> destroy
molecule converge    # apply only
```

It spins up a privileged `geerlingguy/docker-ubuntu2204-ansible:latest`
container with systemd and runs the full role sequence, then asserts the
drop-in, jail, scripts and UFW state.

## Safety notes

- The SSH drop-in is applied with `validate: "sshd -t -f %s"`, so an invalid
  config is rejected before any restart.
- `--check` mode is supported for the module-driven steps; the two
  script-rendering roles and the logrotate validation command behave as
  documented by Ansible in check mode.
- No `shell`/`command` is used where a module exists; the only command tasks
  (logrotate validation, molecule checks) set `changed_when: false`.
