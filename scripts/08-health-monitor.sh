#!/bin/bash
###############################################################################
# 08-health-monitor.sh — Install a health-check script + systemd timer that
# monitors CPU, memory, disk, and failed login attempts.
###############################################################################
set -euo pipefail

DRY_RUN="${DRY_RUN:-false}"
SCRIPT_DIR="${SCRIPT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
MONITOR_SCRIPT="/usr/local/bin/health-monitor.sh"
SERVICE_FILE="/etc/systemd/system/health-monitor.service"
TIMER_FILE="/etc/systemd/system/health-monitor.timer"

run() {
    if [[ "$DRY_RUN" == "true" ]]; then
        echo "[DRY-RUN] $*"
    else
        eval "$@"
    fi
}

echo "--- Health Monitoring Setup ---"

read -rp "CPU usage alert threshold %% [85]: " CPU_THRESHOLD
read -rp "Memory usage alert threshold %% [85]: " MEM_THRESHOLD
read -rp "Disk usage alert threshold %% [85]: " DISK_THRESHOLD
CPU_THRESHOLD="${CPU_THRESHOLD:-85}"
MEM_THRESHOLD="${MEM_THRESHOLD:-85}"
DISK_THRESHOLD="${DISK_THRESHOLD:-85}"

echo "Writing health-check script to $MONITOR_SCRIPT..."
if [[ "$DRY_RUN" == "false" ]]; then
    cat > "$MONITOR_SCRIPT" <<EOF
#!/bin/bash
###############################################################################
# Auto-generated health monitor
###############################################################################
set -euo pipefail

LOG="$SCRIPT_DIR/logs/health-monitor.log"
CPU_THRESHOLD=$CPU_THRESHOLD
MEM_THRESHOLD=$MEM_THRESHOLD
DISK_THRESHOLD=$DISK_THRESHOLD
TS="\$(date '+%Y-%m-%d %H:%M:%S')"

alert() {
    echo "[\$TS] ALERT: \$1" | tee -a "\$LOG"
    logger -t health-monitor "ALERT: \$1"
}

info() {
    echo "[\$TS] INFO: \$1" >> "\$LOG"
}

# --- CPU usage (1-min average as %% of core count) ---
CPU_LOAD=\$(awk '{print \$1}' /proc/loadavg)
CORES=\$(nproc)
CPU_PERCENT=\$(awk -v load="\$CPU_LOAD" -v cores="\$CORES" 'BEGIN { printf "%.0f", (load / cores) * 100 }')
info "CPU load: \${CPU_PERCENT}%% (threshold: \${CPU_THRESHOLD}%%)"
if [[ "\$CPU_PERCENT" -ge "\$CPU_THRESHOLD" ]]; then
    alert "High CPU load: \${CPU_PERCENT}%%"
fi

# --- Memory usage ---
MEM_PERCENT=\$(free | awk '/Mem:/ {printf "%.0f", (\$3/\$2)*100}')
info "Memory usage: \${MEM_PERCENT}%% (threshold: \${MEM_THRESHOLD}%%)"
if [[ "\$MEM_PERCENT" -ge "\$MEM_THRESHOLD" ]]; then
    alert "High memory usage: \${MEM_PERCENT}%%"
fi

# --- Disk usage (root partition) ---
DISK_PERCENT=\$(df / | awk 'NR==2 {gsub("%%","",\$5); print \$5}')
info "Disk usage (/): \${DISK_PERCENT}%% (threshold: \${DISK_THRESHOLD}%%)"
if [[ "\$DISK_PERCENT" -ge "\$DISK_THRESHOLD" ]]; then
    alert "High disk usage on /: \${DISK_PERCENT}%%"
fi

# --- Failed SSH login attempts in last hour ---
if command -v journalctl &>/dev/null; then
    FAILED_LOGINS=\$(journalctl -u ssh --since "-1 hour" 2>/dev/null | grep -c "Failed password" || true)
    info "Failed SSH logins (last hour): \$FAILED_LOGINS"
    if [[ "\$FAILED_LOGINS" -ge 10 ]]; then
        alert "\$FAILED_LOGINS failed SSH login attempts in the last hour"
    fi
fi

# --- Fail2Ban banned IP count ---
if command -v fail2ban-client &>/dev/null; then
    BANNED=\$(fail2ban-client status sshd 2>/dev/null | grep "Currently banned" | awk -F: '{print \$2}' | tr -d ' ' || echo 0)
    info "Currently banned IPs (sshd jail): \$BANNED"
fi

info "Health check complete."
EOF
    chmod +x "$MONITOR_SCRIPT"
else
    echo "[DRY-RUN] Would write executable $MONITOR_SCRIPT"
fi

echo "Creating systemd service..."
if [[ "$DRY_RUN" == "false" ]]; then
    cat > "$SERVICE_FILE" <<EOF
[Unit]
Description=Server Health Monitor
After=network.target

[Service]
Type=oneshot
ExecStart=$MONITOR_SCRIPT
EOF
else
    echo "[DRY-RUN] Would write $SERVICE_FILE"
fi

echo "Creating systemd timer (runs every 15 minutes)..."
if [[ "$DRY_RUN" == "false" ]]; then
    cat > "$TIMER_FILE" <<EOF
[Unit]
Description=Run Server Health Monitor every 15 minutes

[Timer]
OnBootSec=2min
OnUnitActiveSec=15min
Unit=health-monitor.service

[Install]
WantedBy=timers.target
EOF
else
    echo "[DRY-RUN] Would write $TIMER_FILE"
fi

run "systemctl daemon-reload"
run "systemctl enable --now health-monitor.timer"

echo "Health monitor installed. Check status with:"
echo "    systemctl status health-monitor.timer"
echo "    systemctl list-timers health-monitor.timer"
echo "    tail -f $SCRIPT_DIR/logs/health-monitor.log"

echo "Running an initial health check now..."
run "bash '$MONITOR_SCRIPT'"
