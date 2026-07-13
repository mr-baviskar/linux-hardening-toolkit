#!/bin/bash
###############################################################################
# 06-logrotate.sh — Configure logrotate for toolkit logs and common app logs
###############################################################################
set -euo pipefail

DRY_RUN="${DRY_RUN:-false}"
SCRIPT_DIR="${SCRIPT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"

run() {
    if [[ "$DRY_RUN" == "true" ]]; then
        echo "[DRY-RUN] $*"
    else
        eval "$@"
    fi
}

echo "--- Logrotate Setup ---"

if ! command -v logrotate &>/dev/null; then
    echo "Installing logrotate..."
    run "apt-get update -qq"
    run "apt-get install -y logrotate"
fi

LOGROTATE_CONF="/etc/logrotate.d/server-hardening-toolkit"

echo "Writing logrotate config for toolkit logs at $SCRIPT_DIR/logs..."
if [[ "$DRY_RUN" == "false" ]]; then
    cat > "$LOGROTATE_CONF" <<EOF
$SCRIPT_DIR/logs/*.log {
    weekly
    rotate 8
    compress
    delaycompress
    missingok
    notifempty
    create 640 root root
    size 10M
}
EOF
else
    echo "[DRY-RUN] Would write $LOGROTATE_CONF"
fi

echo "Testing logrotate config..."
if [[ "$DRY_RUN" == "false" ]]; then
    logrotate -d "$LOGROTATE_CONF" 2>&1 | head -n 20
else
    echo "[DRY-RUN] Would run: logrotate -d $LOGROTATE_CONF"
fi

echo "Logrotate configured. Runs automatically via daily cron (/etc/cron.daily/logrotate)."
