#!/bin/bash
###############################################################################
# setup.sh — Linux Server Hardening & Automation Toolkit
# Main orchestrator: runs all hardening modules in sequence.
#
# Usage:
#   sudo ./setup.sh              # run all modules
#   sudo ./setup.sh --dry-run    # show what would happen, change nothing
#   sudo ./setup.sh --only 03    # run a single module by number
###############################################################################

set -euo pipefail

# ---------- Config ----------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_DIR="$SCRIPT_DIR/logs"
LOG_FILE="$LOG_DIR/setup_$(date +%F_%H-%M-%S).log"
STATE_DIR="${STATE_DIR:-/var/lib/server-hardening-toolkit}"
DRY_RUN=false
ONLY_MODULE=""

mkdir -p "$LOG_DIR"
# Root-only state dir shared between modules (avoids world-writable /tmp files).
mkdir -p -m 700 "$STATE_DIR"

# ---------- Colors ----------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

# ---------- Logging ----------
log() {
    local level="$1"; shift
    local msg="$*"
    local ts
    ts="$(date '+%Y-%m-%d %H:%M:%S')"
    echo -e "[$ts] [$level] $msg" | tee -a "$LOG_FILE"
}

info()  { log "INFO"  "${GREEN}$*${NC}"; }
warn()  { log "WARN"  "${YELLOW}$*${NC}"; }
error() { log "ERROR" "${RED}$*${NC}"; }

# ---------- Parse args ----------
while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run) DRY_RUN=true; shift ;;
        --only)
            if [[ $# -lt 2 ]]; then
                error "--only requires a module number (e.g. --only 03)"
                exit 1
            fi
            ONLY_MODULE="$2"; shift 2 ;;
        -h|--help)
            echo "Usage: sudo ./setup.sh [--dry-run] [--only <module-number>]"
            exit 0
            ;;
        *) error "Unknown option: $1"; exit 1 ;;
    esac
done

export DRY_RUN
export SCRIPT_DIR
export LOG_FILE
export STATE_DIR

# ---------- Pre-flight checks ----------
if [[ $EUID -ne 0 ]]; then
    error "This script must be run as root (use sudo)."
    exit 1
fi

if ! grep -qi ubuntu /etc/os-release 2>/dev/null; then
    warn "This toolkit is designed for Ubuntu Server. Proceeding anyway..."
fi

info "=========================================="
info " Linux Server Hardening Toolkit — Starting"
info " Dry run: $DRY_RUN"
info " Log file: $LOG_FILE"
info "=========================================="

# ---------- Run modules ----------
FAILED_MODULES=()
RAN_MODULES=0

for script in "$SCRIPT_DIR"/scripts/*.sh; do
    module_name="$(basename "$script")"
    module_num="${module_name%%-*}"

    if [[ -n "$ONLY_MODULE" && "$module_num" != "$ONLY_MODULE" ]]; then
        continue
    fi

    RAN_MODULES=$((RAN_MODULES + 1))

    info "------------------------------------------"
    info "Running module: $module_name"
    info "------------------------------------------"

    if bash "$script"; then
        info "✔ $module_name completed successfully"
    else
        error "✘ $module_name FAILED (exit code $?)"
        FAILED_MODULES+=("$module_name")
    fi
done

if [[ -n "$ONLY_MODULE" && "$RAN_MODULES" -eq 0 ]]; then
    error "No module matched --only $ONLY_MODULE (expected e.g. 01..08)."
    exit 1
fi

# ---------- Summary ----------
info "=========================================="
if [[ ${#FAILED_MODULES[@]} -eq 0 ]]; then
    info "All modules completed successfully."
else
    error "The following modules failed:"
    for m in "${FAILED_MODULES[@]}"; do
        error "  - $m"
    done
fi
info "Full log saved to: $LOG_FILE"
info "=========================================="
