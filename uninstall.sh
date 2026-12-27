# One-line uninstaller for console-x (Linux and macOS).
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/edssh/psychic-memory/main/uninstall.sh | bash
#
# Optional environment overrides:
#   CONSOLE_X_HOME      install directory (default: ~/.local/share/console-x)
#   CONSOLE_X_BIN_DIR   launcher directory (default: ~/.local/bin)

set -euo pipefail

INSTALL_DIR="${CONSOLE_X_HOME:-$HOME/.local/share/console-x}"
BIN_DIR="${CONSOLE_X_BIN_DIR:-$HOME/.local/bin}"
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
  LAUNCHER_SRC="$(sed -n 's|^# console-x root: \(.*\)$|\1|p' "$LAUNCHER" | head -1)"
fi

say "Stopping running console-x processes"
if [[ -x "$LAUNCHER" ]]; then
  "$LAUNCHER" stop >/dev/null 2>&1 || true
  sleep 0.5
fi
for root in "$INSTALL_DIR" ${LAUNCHER_SRC:+"$LAUNCHER_SRC"}; do
  [[ -n "$root" ]] || continue
  pkill -TERM -f "$root/bin/encore-" 2>/dev/null || true
done
sleep 1
for root in "$INSTALL_DIR" ${LAUNCHER_SRC:+"$LAUNCHER_SRC"}; do
  [[ -n "$root" ]] || continue
  pkill -KILL -f "$root/bin/encore-" 2>/dev/null || true
done

if [[ -e "$LAUNCHER" || -L "$LAUNCHER" ]]; then
  rm -f -- "$LAUNCHER"
  say "Removed launcher $LAUNCHER"
else
  say "Launcher not found at $LAUNCHER (skipped)"
fi

if [[ -e "$INSTALL_DIR" ]]; then
  rm -rf -- "$INSTALL_DIR"
  say "Removed $INSTALL_DIR"
else
  say "Install directory not found at $INSTALL_DIR (skipped)"
fi

say "Uninstalled successfully."
