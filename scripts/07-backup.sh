#!/bin/bash
###############################################################################
# 07-backup.sh — Set up automated backups of /etc and specified directories
###############################################################################
set -euo pipefail

DRY_RUN="${DRY_RUN:-false}"
SCRIPT_DIR="${SCRIPT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
BACKUP_DIR="/var/backups/server-hardening-toolkit"
BACKUP_SCRIPT_PATH="/usr/local/bin/run-backup.sh"

run() {
    if [[ "$DRY_RUN" == "true" ]]; then
        echo "[DRY-RUN] $*"
    else
        eval "$@"
    fi
}

echo "--- Backup Automation Setup ---"

read -rp "Backup destination directory [$BACKUP_DIR]: " CUSTOM_DIR
BACKUP_DIR="${CUSTOM_DIR:-$BACKUP_DIR}"

read -rp "Additional directories to back up besides /etc (space-separated, blank to skip): " EXTRA_DIRS
read -rp "Retention in days [7]: " RETENTION_DAYS
RETENTION_DAYS="${RETENTION_DAYS:-7}"

run "mkdir -p '$BACKUP_DIR'"

echo "Writing backup runner script to $BACKUP_SCRIPT_PATH..."
if [[ "$DRY_RUN" == "false" ]]; then
    cat > "$BACKUP_SCRIPT_PATH" <<EOF
#!/bin/bash
###############################################################################
# Auto-generated backup script — run-backup.sh
###############################################################################
set -euo pipefail

BACKUP_DIR="$BACKUP_DIR"
RETENTION_DAYS="$RETENTION_DAYS"
DATE="\$(date +%F_%H-%M-%S)"
HOSTNAME="\$(hostname)"
ARCHIVE="\$BACKUP_DIR/backup-\${HOSTNAME}-\${DATE}.tar.gz"
LOG="$SCRIPT_DIR/logs/backup.log"

DIRS_TO_BACKUP="/etc $EXTRA_DIRS"

echo "[\$(date)] Starting backup..." >> "\$LOG"

tar -czf "\$ARCHIVE" \$DIRS_TO_BACKUP 2>> "\$LOG" || {
    echo "[\$(date)] Backup FAILED" >> "\$LOG"
    exit 1
}

echo "[\$(date)] Backup created: \$ARCHIVE (\$(du -h "\$ARCHIVE" | cut -f1))" >> "\$LOG"

# Prune old backups
find "\$BACKUP_DIR" -name "backup-*.tar.gz" -mtime "+\$RETENTION_DAYS" -delete
echo "[\$(date)] Pruned backups older than \$RETENTION_DAYS days" >> "\$LOG"

echo "[\$(date)] Backup complete." >> "\$LOG"
EOF
    chmod +x "$BACKUP_SCRIPT_PATH"
else
    echo "[DRY-RUN] Would write executable $BACKUP_SCRIPT_PATH"
fi

echo "Scheduling nightly backup via cron (2:00 AM)..."
CRON_LINE="0 2 * * * root $BACKUP_SCRIPT_PATH"
CRON_FILE="/etc/cron.d/server-hardening-backup"

if [[ "$DRY_RUN" == "false" ]]; then
    echo "$CRON_LINE" > "$CRON_FILE"
    chmod 644 "$CRON_FILE"
else
    echo "[DRY-RUN] Would write $CRON_FILE with: $CRON_LINE"
fi

echo "Running an initial backup now..."
run "bash '$BACKUP_SCRIPT_PATH'"

echo "Backup automation configured. Backups stored in: $BACKUP_DIR"
