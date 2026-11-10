#!/bin/bash
###############################################################################
# 01-users.sh — Create admin user, groups, and prepare SSH key directory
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

echo "--- User & Group Setup ---"

read -rp "Enter new admin username: " NEW_USER
if [[ -z "$NEW_USER" ]]; then
    echo "ERROR: username cannot be empty." >&2
    exit 1
fi
if ! [[ "$NEW_USER" =~ ^[a-z_][a-z0-9_-]*$ ]]; then
    echo "ERROR: '$NEW_USER' is not a valid username (lowercase letters, digits, '_' or '-')." >&2
    exit 1
fi
read -rp "Add to a custom group (e.g. 'developers')? [leave blank to skip]: " CUSTOM_GROUP

if id "$NEW_USER" &>/dev/null; then
    echo "User '$NEW_USER' already exists, skipping creation."
else
    run "adduser --gecos '' --disabled-password '$NEW_USER'"
    echo "User '$NEW_USER' created (password login disabled — SSH key only)."
fi

# Add to sudo group
run "usermod -aG sudo '$NEW_USER'"
echo "Added '$NEW_USER' to sudo group."

# Optional custom group
if [[ -n "$CUSTOM_GROUP" ]]; then
    if ! getent group "$CUSTOM_GROUP" &>/dev/null; then
        run "groupadd '$CUSTOM_GROUP'"
        echo "Created group '$CUSTOM_GROUP'."
    fi
    run "usermod -aG '$CUSTOM_GROUP' '$NEW_USER'"
    echo "Added '$NEW_USER' to '$CUSTOM_GROUP'."
fi

# Prepare .ssh directory
USER_HOME="/home/$NEW_USER"
run "mkdir -p '$USER_HOME/.ssh'"
run "touch '$USER_HOME/.ssh/authorized_keys'"
run "chmod 700 '$USER_HOME/.ssh'"
run "chmod 600 '$USER_HOME/.ssh/authorized_keys'"
run "chown -R '$NEW_USER:$NEW_USER' '$USER_HOME/.ssh'"

echo ""
echo ">>> IMPORTANT: Add your public key now, from your LOCAL machine, run:"
echo "    ssh-copy-id -i ~/.ssh/id_ed25519.pub $NEW_USER@<server-ip>"
echo ">>> Do this BEFORE running the SSH hardening module, or you will lock yourself out."
echo ""

# Persist username for later modules (e.g. SSH hardening allowlist)
if [[ "$DRY_RUN" == "false" ]]; then
    mkdir -p -m 700 "$STATE_DIR"
    printf '%s\n' "$NEW_USER" > "$STATE_DIR/admin_user"
    chmod 600 "$STATE_DIR/admin_user"
else
    echo "[DRY-RUN] Would record admin user '$NEW_USER' for later modules"
fi
