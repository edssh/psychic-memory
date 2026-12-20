#!/usr/bin/env bash
# One-line uninstaller for console-x (Linux and macOS).
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/edssh/psychic-memory/main/uninstall.sh | bash
#
# Optional environment overrides:
#   CONSOLE_X_HOME      install directory (default: ~/.local/share/console-x)
#   CONSOLE_X_BIN_DIR   launcher directory (default: ~/.local/bin)
#   ESCAVE_HOME / ESCAVE_BIN_DIR are accepted as legacy fallbacks.

set -euo pipefail

INSTALL_DIR="${CONSOLE_X_HOME:-${ESCAVE_HOME:-$HOME/.local/share/console-x}}"
BIN_DIR="${CONSOLE_X_BIN_DIR:-${ESCAVE_BIN_DIR:-$HOME/.local/bin}}"
LAUNCHER="$BIN_DIR/console-x"

say() { printf '[console-x] %s\n' "$*"; }

# Safety guard: never remove the root directory or the user's home directory.
if [[ -z "$INSTALL_DIR" || "$INSTALL_DIR" == "/" || "$INSTALL_DIR" == "$HOME" || "$INSTALL_DIR" == "$HOME/" ]]; then
  printf '[console-x] ERROR: refusing to remove unsafe install path: %s\n' "$INSTALL_DIR" >&2
  exit 1
fi

# Resolve the source checkout the launcher points at (may differ from INSTALL_DIR
# when installed from a local checkout via CONSOLE_X_SRC).
LAUNCHER_SRC=""
if [[ -f "$LAUNCHER" ]]; then
  LAUNCHER_SRC="$(sed -n 's|^exec "\(.*\)/scripts/run\.sh".*|\1|p' "$LAUNCHER" | head -1)"
fi

stop_matching() {
  local pattern="$1"
  pkill -TERM -f "$pattern" 2>/dev/null || true
}

say "Stopping running console-x processes"
for root in "$INSTALL_DIR" ${LAUNCHER_SRC:+"$LAUNCHER_SRC"}; do
  [[ -n "$root" ]] || continue
  stop_matching "$root/scripts/run.sh"
  stop_matching "$root/bin/encore-"
  stop_matching "$root/frontend/app.py"
done
sleep 1

if [[ -e "$LAUNCHER" || -L "$LAUNCHER" ]]; then
  rm -f -- "$LAUNCHER"
  say "Removed launcher $LAUNCHER"
else
  say "Launcher not found at $LAUNCHER (skipped)"
fi

# Clean up the pre-rebrand launcher name if it was created earlier.
LEGACY_LAUNCHER="$BIN_DIR/escave-console"
if [[ -e "$LEGACY_LAUNCHER" || -L "$LEGACY_LAUNCHER" ]]; then
  rm -f -- "$LEGACY_LAUNCHER"
  say "Removed legacy launcher $LEGACY_LAUNCHER"
fi

if [[ -e "$INSTALL_DIR" ]]; then
  rm -rf -- "$INSTALL_DIR"
  say "Removed $INSTALL_DIR"
else
  say "Install directory not found at $INSTALL_DIR (skipped)"
fi

# Clean up the pre-rebrand install directory if it exists and differs.
LEGACY_INSTALL="$HOME/.local/share/escave"
if [[ "$LEGACY_INSTALL" != "$INSTALL_DIR" && -e "$LEGACY_INSTALL" ]]; then
  rm -rf -- "$LEGACY_INSTALL"
  say "Removed legacy install directory $LEGACY_INSTALL"
fi

say "Uninstalled successfully."
