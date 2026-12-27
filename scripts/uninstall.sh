#!/bin/bash
# Remove Crackinate, its CLI, sudoers rule, LaunchAgent and settings.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "${ROOT}/scripts/common.sh"

stop_app

FAILED=0
remove() {
    [ -e "$1" ] || [ -L "$1" ] || return 0
    if rm -rf "$1" 2>/dev/null || sudo rm -rf "$1"; then
        ok "Removed $1"
    else
        warn "Couldn't remove $1"
        FAILED=1
    fi
}

remove "$LAUNCH_AGENT"
remove "$APP_PATH"
remove "$CLI_DEST"
remove "$SUDOERS_FILE"
remove "$HOME/Library/Application Support/${APP_NAME}"
if defaults delete "$DEFAULTS_DOMAIN" 2>/dev/null; then ok "Cleared settings"; fi

[ "$FAILED" -eq 0 ] || die "Some files are still there; see the warnings above."
ok "${APP_NAME} is uninstalled"
