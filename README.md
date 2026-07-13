# Linux Server Hardening & Automation Toolkit

Modular Bash toolkit that automates baseline Ubuntu Server hardening:
user/SSH setup, firewall, intrusion prevention, automatic security patching,
log rotation, backups, and health monitoring.

## Tech Stack
Ubuntu Server · Bash · SSH · UFW · Fail2Ban · Cron · Systemd · Logrotate

## Features
- Creates an admin user + group, prepares SSH key auth
- Hardens SSH (disables root login & password auth, optional port change)
- Configures UFW with deny-by-default policy
- Installs & configures Fail2Ban against brute-force attempts
- Enables unattended-upgrades for automatic security patches
- Rotates toolkit + application logs
- Nightly automated backups of `/etc` (+ custom dirs) with retention pruning
- Health monitoring (CPU/memory/disk/failed logins) via systemd timer

## Project Structure
```
server-hardening-toolkit/
├── setup.sh                  # main orchestrator
├── scripts/
│   ├── 01-users.sh
│   ├── 02-ssh-hardening.sh
│   ├── 03-firewall.sh
│   ├── 04-fail2ban.sh
│   ├── 05-auto-updates.sh
│   ├── 06-logrotate.sh
│   ├── 07-backup.sh
│   └── 08-health-monitor.sh
├── configs/                  # reference copies of generated configs
├── cron/                     # reference listing of installed cron jobs
├── systemd/                  # reference copies of installed unit files
├── logs/                     # setup.sh run logs land here
└── README.md
```

## Prerequisites
- A test target: a VM (VirtualBox/VMware), a cloud VPS, or LXC container
  running **Ubuntu Server 22.04+**. Do **not** run this against a machine
  you can't afford to lock yourself out of until you've tested it in a VM.
- SSH key pair on your local machine (`ssh-keygen -t ed25519`)
- Root or sudo access on the target

## Step-by-Step: Running It

### 1. Get the code onto the target server
```bash
git clone <your-repo-url> server-hardening-toolkit
cd server-hardening-toolkit
chmod +x setup.sh scripts/*.sh
```

### 2. (Recommended) Take a VM snapshot
If you're in VirtualBox/VMware, snapshot now. SSH/firewall mistakes are the
#1 way to lock yourself out — a snapshot means "undo" is one click away.

### 3. Dry run first
See exactly what every module would do without changing anything:
```bash
sudo ./setup.sh --dry-run
```

### 4. Run user setup and add your SSH key
```bash
sudo ./setup.sh --only 01
```
Then **from your local machine**, before going further:
```bash
ssh-copy-id -i ~/.ssh/id_ed25519.pub youruser@<server-ip>
```
Verify you can log in with the key before continuing.

### 5. Run the rest
```bash
sudo ./setup.sh
```
This runs all remaining modules in order: SSH hardening → firewall →
Fail2Ban → auto-updates → logrotate → backups → health monitoring.

**Important:** after module 02 (SSH hardening) runs, **open a second
terminal and test the new SSH connection** (new port, key-only auth)
*before* closing your current session.

### 6. Run a single module later
```bash
sudo ./setup.sh --only 04    # e.g. re-run just Fail2Ban
```

## Verifying Everything Worked
```bash
# Firewall
sudo ufw status verbose

# Fail2Ban
sudo fail2ban-client status
sudo fail2ban-client status sshd

# SSH config
sudo sshd -t && echo "config valid"

# Auto-updates
sudo unattended-upgrade --dry-run --debug

# Health monitor
systemctl list-timers health-monitor.timer
tail -f logs/health-monitor.log

# Backups
ls -lh /var/backups/server-hardening-toolkit/
tail -f logs/backup.log
```

## Safety Notes
- Every destructive step backs up the file it modifies (timestamped) before
  changing it (see `/etc/ssh/sshd_config.bak.*`).
- `sshd -t` validates syntax before restarting SSH — if it fails, the script
  restores the backup automatically.
- `--dry-run` is supported on every module.
- All actions are logged to `logs/setup_<timestamp>.log`.

## License
MIT — see LICENSE.
