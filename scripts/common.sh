# Shared by install.sh and uninstall.sh. Source it; don't run it.

APP_NAME="Crackinate"
APP_PATH="/Applications/${APP_NAME}.app"
CLI_DEST="/usr/local/bin/crackinate"
SUDOERS_FILE="/etc/sudoers.d/crackinate"
AGENT_LABEL="com.crackinate.app"
LAUNCH_AGENT="$HOME/Library/LaunchAgents/${AGENT_LABEL}.plist"
DEFAULTS_DOMAIN="com.crackinate.app"

ok()   { printf '\033[0;32m✓ %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m⚠ %s\033[0m\n' "$*"; }
die()  { printf '\033[0;31m✗ %s\033[0m\n' "$*" >&2; exit 1; }

sleep_is_disabled() {
    pmset -g live | awk '$1 == "SleepDisabled" { found = ($2 == "1") } END { exit !found }'
}

# Stop the app, then make sure the Mac can sleep again. `disablesleep` outlives the app,
# so this has to succeed before the app or its sudoers rule is removed.
stop_app() {
    # Unload first, or launchd restarts the app after it's stopped.
    launchctl bootout "gui/$(id -u)/${AGENT_LABEL}" 2>/dev/null || true
    pkill -x "$APP_NAME" 2>/dev/null || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        pgrep -x "$APP_NAME" >/dev/null || break
        sleep 0.5
    done
    if pgrep -x "$APP_NAME" >/dev/null; then die "$APP_NAME is still running. Quit it and try again."; fi

    if sleep_is_disabled; then
        echo "Turning normal sleep back on..."
        sudo -n pmset -a disablesleep 0 2>/dev/null || sudo pmset -a disablesleep 0 || true
        if sleep_is_disabled; then
            die "Couldn't turn sleep back on. Run 'sudo pmset -a disablesleep 0', then try again."
        fi
        ok "Normal sleep restored"
    fi
}
