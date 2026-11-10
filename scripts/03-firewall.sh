#!/bin/bash
###############################################################################
# 03-firewall.sh — Configure UFW: deny-by-default, allow SSH/HTTP/HTTPS
###############################################################################
set -euo pipefail

DRY_RUN="${DRY_RUN:-false}"
STATE_DIR="${STATE_DIR:-/var/lib/server-hardening-toolkit}"

run() {
    if [[ "$DRY_RUN" == "true" ]]; then
        echo "[DRY-RUN] $*"
    else
        eval "$@"
    fi
}

echo "--- Firewall (UFW) Setup ---"

if ! command -v ufw &>/dev/null; then
    echo "Installing ufw..."
    run "apt-get update -qq"
    run "apt-get install -y ufw"
fi

SSH_PORT=22
[[ -f "$STATE_DIR/ssh_port" ]] && SSH_PORT="$(cat "$STATE_DIR/ssh_port")"

read -rp "Allow HTTP (80)? [y/N]: " ALLOW_HTTP
read -rp "Allow HTTPS (443)? [y/N]: " ALLOW_HTTPS
read -rp "Any additional ports to open? (space-separated, blank to skip): " EXTRA_PORTS

echo "Setting default policies: deny incoming, allow outgoing..."
run "ufw default deny incoming"
run "ufw default allow outgoing"

echo "Allowing SSH on port $SSH_PORT..."
run "ufw limit ${SSH_PORT}/tcp comment 'SSH (rate-limited)'"

if [[ "${ALLOW_HTTP,,}" == "y" ]]; then
    run "ufw allow 80/tcp comment 'HTTP'"
fi

if [[ "${ALLOW_HTTPS,,}" == "y" ]]; then
    run "ufw allow 443/tcp comment 'HTTPS'"
fi

if [[ -n "$EXTRA_PORTS" ]]; then
    for port in $EXTRA_PORTS; do
        run "ufw allow '${port}/tcp'"
    done
fi

echo "Enabling UFW..."
run "ufw --force enable"

echo "Current firewall status:"
if [[ "$DRY_RUN" == "false" ]]; then
    ufw status verbose
else
    echo "[DRY-RUN] Would show: ufw status verbose"
fi
