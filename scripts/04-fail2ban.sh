#!/bin/bash
###############################################################################
# 04-fail2ban.sh — Install and configure Fail2Ban for SSH brute-force protection
###############################################################################
set -euo pipefail

DRY_RUN="${DRY_RUN:-false}"
SCRIPT_DIR="${SCRIPT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
STATE_DIR="${STATE_DIR:-/var/lib/server-hardening-toolkit}"

run() {
    if [[ "$DRY_RUN" == "true" ]]; then
        echo "[DRY-RUN] $*"
    else
        eval "$@"
    fi
}

echo "--- Fail2Ban Setup ---"

if ! command -v fail2ban-client &>/dev/null; then
    echo "Installing fail2ban..."
    run "apt-get update -qq"
    run "apt-get install -y fail2ban"
fi

SSH_PORT=22
[[ -f "$STATE_DIR/ssh_port" ]] && SSH_PORT="$(cat "$STATE_DIR/ssh_port")"

JAIL_LOCAL="/etc/fail2ban/jail.local"

echo "Writing jail.local with SSH port $SSH_PORT..."
if [[ "$DRY_RUN" == "false" ]]; then
    cat > "$JAIL_LOCAL" <<EOF
[DEFAULT]
bantime  = 1h
findtime = 10m
maxretry = 5
backend  = systemd
ignoreip = 127.0.0.1/8 ::1

[sshd]
enabled  = true
port     = $SSH_PORT
filter   = sshd
logpath  = %(sshd_log)s
maxretry = 4
bantime  = 2h

[ufw]
enabled  = false
EOF
else
    echo "[DRY-RUN] Would write $JAIL_LOCAL with SSH port $SSH_PORT"
fi

run "systemctl enable fail2ban"
run "systemctl restart fail2ban"

echo "Fail2Ban status:"
if [[ "$DRY_RUN" == "false" ]]; then
    sleep 1
    fail2ban-client status
    fail2ban-client status sshd || true
else
    echo "[DRY-RUN] Would show: fail2ban-client status"
fi
