#!/bin/bash
###############################################################################
# 05-auto-updates.sh — Configure unattended-upgrades for automatic security patches
###############################################################################
set -euo pipefail

DRY_RUN="${DRY_RUN:-false}"

run() {
    if [[ "$DRY_RUN" == "true" ]]; then
        echo "[DRY-RUN] $*"
    else
        eval "$@"
    fi
}

echo "--- Automatic Security Updates Setup ---"

run "apt-get update -qq"
run "apt-get install -y unattended-upgrades apt-listchanges"

AUTO_UPGRADES_FILE="/etc/apt/apt.conf.d/20auto-upgrades"
UNATTENDED_FILE="/etc/apt/apt.conf.d/50unattended-upgrades"

echo "Enabling daily auto-update checks..."
if [[ "$DRY_RUN" == "false" ]]; then
    cat > "$AUTO_UPGRADES_FILE" <<EOF
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Download-Upgradeable-Packages "1";
APT::Periodic::AutocleanInterval "7";
APT::Periodic::Unattended-Upgrade "1";
EOF
else
    echo "[DRY-RUN] Would write $AUTO_UPGRADES_FILE"
fi

echo "Configuring unattended-upgrades to apply security patches only..."
if [[ "$DRY_RUN" == "false" ]]; then
    if [[ -f "$UNATTENDED_FILE" ]]; then
        cp "$UNATTENDED_FILE" "${UNATTENDED_FILE}.bak.$(date +%F_%H-%M-%S)"
        sed -i 's|^//\(.*"\${distro_id}:\${distro_codename}-security";\)|\1|' "$UNATTENDED_FILE" || true
        sed -i 's|^//Unattended-Upgrade::Automatic-Reboot "false";|Unattended-Upgrade::Automatic-Reboot "false";|' "$UNATTENDED_FILE" || true
        sed -i 's|^//Unattended-Upgrade::Remove-Unused-Dependencies "false";|Unattended-Upgrade::Remove-Unused-Dependencies "true";|' "$UNATTENDED_FILE" || true
    else
        echo "WARNING: $UNATTENDED_FILE not found after install — using package defaults."
    fi
else
    echo "[DRY-RUN] Would edit $UNATTENDED_FILE (enable security repo, disable auto-reboot, remove unused deps)"
fi

echo "Enabling and starting unattended-upgrades service..."
run "systemctl enable unattended-upgrades"
run "systemctl restart unattended-upgrades"

echo "Testing configuration with a dry run..."
if [[ "$DRY_RUN" == "false" ]]; then
    unattended-upgrade --dry-run --debug 2>&1 | tail -n 20
else
    echo "[DRY-RUN] Would run: unattended-upgrade --dry-run --debug"
fi
