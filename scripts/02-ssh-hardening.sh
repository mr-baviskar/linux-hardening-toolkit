#!/bin/bash
###############################################################################
# 02-ssh-hardening.sh — Harden SSH: disable root login, enforce key auth,
# optionally change port, restrict to admin user/group.
###############################################################################
set -euo pipefail

DRY_RUN="${DRY_RUN:-false}"
STATE_DIR="${STATE_DIR:-/var/lib/server-hardening-toolkit}"
SSHD_CONFIG="/etc/ssh/sshd_config"
BACKUP="/etc/ssh/sshd_config.bak.$(date +%F_%H-%M-%S)"

run() {
    if [[ "$DRY_RUN" == "true" ]]; then
        echo "[DRY-RUN] $*"
    else
        eval "$@"
    fi
}

echo "--- SSH Hardening ---"

ADMIN_USER="unknown"
[[ -f "$STATE_DIR/admin_user" ]] && ADMIN_USER="$(cat "$STATE_DIR/admin_user")"

if [[ "$ADMIN_USER" != "unknown" ]]; then
    KEY_FILE="/home/$ADMIN_USER/.ssh/authorized_keys"
    if [[ ! -s "$KEY_FILE" ]]; then
        echo "WARNING: No SSH key found in $KEY_FILE for user '$ADMIN_USER'."
        read -rp "Continue and disable password auth anyway? This may lock you out. [y/N]: " CONFIRM
        if [[ "${CONFIRM,,}" != "y" ]]; then
            echo "Aborting SSH hardening. Add your key first with ssh-copy-id."
            exit 1
        fi
    fi
fi

read -rp "Change SSH port from default 22? (recommended) [y/N]: " CHANGE_PORT
SSH_PORT=22
if [[ "${CHANGE_PORT,,}" == "y" ]]; then
    read -rp "Enter new SSH port (e.g. 2222): " SSH_PORT
fi

echo "Backing up $SSHD_CONFIG to $BACKUP"
run "cp '$SSHD_CONFIG' '$BACKUP'"

apply_setting() {
    local key="$1" value="$2"
    if grep -qE "^#?${key}\s" "$SSHD_CONFIG"; then
        run "sed -i 's/^#\?${key}.*/${key} ${value}/' '$SSHD_CONFIG'"
    else
        run "echo '${key} ${value}' >> '$SSHD_CONFIG'"
    fi
}

apply_setting "PermitRootLogin" "no"
apply_setting "PasswordAuthentication" "no"
apply_setting "PubkeyAuthentication" "yes"
apply_setting "KbdInteractiveAuthentication" "no"
apply_setting "UsePAM" "yes"
apply_setting "X11Forwarding" "no"
apply_setting "MaxAuthTries" "3"
apply_setting "ClientAliveInterval" "300"
apply_setting "ClientAliveCountMax" "2"
apply_setting "Port" "$SSH_PORT"

if [[ "$ADMIN_USER" != "unknown" ]]; then
    if ! grep -q "^AllowUsers" "$SSHD_CONFIG"; then
        run "echo 'AllowUsers $ADMIN_USER' >> '$SSHD_CONFIG'"
    fi
fi

echo "Validating sshd config syntax..."
if [[ "$DRY_RUN" == "false" ]]; then
    if sshd -t; then
        echo "Config OK. Restarting SSH service..."
        # Ubuntu/Debian ship the unit as 'ssh'; fall back to 'sshd' elsewhere.
        systemctl restart ssh 2>/dev/null || systemctl restart sshd
        echo "SSH hardened. New port: $SSH_PORT"
        echo ">>> Test this in a NEW terminal before closing this session:"
        echo "    ssh -p $SSH_PORT $ADMIN_USER@<server-ip>"
    else
        echo "sshd config test FAILED. Restoring backup."
        cp "$BACKUP" "$SSHD_CONFIG"
        exit 1
    fi
else
    echo "[DRY-RUN] Would validate config and restart sshd"
fi

echo ">>> Remember to update your firewall rule for port $SSH_PORT (handled in 03-firewall.sh)"
if [[ "$DRY_RUN" == "false" ]]; then
    mkdir -p -m 700 "$STATE_DIR"
    printf '%s\n' "$SSH_PORT" > "$STATE_DIR/ssh_port"
    chmod 600 "$STATE_DIR/ssh_port"
else
    echo "[DRY-RUN] Would record SSH port $SSH_PORT for later modules"
fi
