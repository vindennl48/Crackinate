#!/bin/bash
# Build Crackinate and install or upgrade it. Settings and the one-time setup are kept.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "${ROOT}/scripts/common.sh"

# Build before touching the installed copy, so a failed build changes nothing.
echo "Building..."
make -C "$ROOT" app
BUNDLE="${ROOT}/.build/release/${APP_NAME}.app"
[ -d "$BUNDLE" ] || die "No app bundle at ${BUNDLE}"

stop_app

rm -rf "$APP_PATH"
cp -R "$BUNDLE" "$APP_PATH"
ok "Installed ${APP_PATH}"
# Leave only the installed copy.
rm -rf "$BUNDLE"

CLI_SRC="${APP_PATH}/Contents/MacOS/CrackinateCLI"
# A link, so the command always matches the installed app.
if [ "$(readlink "$CLI_DEST" 2>/dev/null)" = "$CLI_SRC" ]; then
    ok "CLI is already linked"
elif sudo mkdir -p "$(dirname "$CLI_DEST")" && sudo ln -sf "$CLI_SRC" "$CLI_DEST"; then
    ok "Linked ${CLI_DEST}"
else
    warn "CLI not linked. To do it later: sudo ln -sf ${CLI_SRC} ${CLI_DEST}"
fi

# With Launch at Login on, start through launchd so crash restart works straight away.
if [ -f "$LAUNCH_AGENT" ] && launchctl bootstrap "gui/$(id -u)" "$LAUNCH_AGENT"; then
    ok "Started ${APP_NAME}"
else
    echo "Start it with: open ${APP_PATH}"
fi
