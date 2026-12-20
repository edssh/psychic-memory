#!/usr/bin/env bash
# One-line installer for console-x from prebuilt release binaries.
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/edssh/psychic-memory/main/install.sh | bash
#
# Optional environment overrides:
#   CONSOLE_X_REPO      git clone URL (default: https://github.com/edssh/psychic-memory.git)
#   CONSOLE_X_REF       git ref/branch to install (default: main)
#   CONSOLE_X_HOME      install directory (default: ~/.local/share/console-x)
#   CONSOLE_X_BIN_DIR   launcher directory (default: ~/.local/bin)
#   CONSOLE_X_SRC       use an existing local checkout instead of cloning

set -euo pipefail

REPO_URL="${CONSOLE_X_REPO:-https://github.com/edssh/psychic-memory.git}"
REF="${CONSOLE_X_REF:-main}"
INSTALL_DIR="${CONSOLE_X_HOME:-$HOME/.local/share/console-x}"
BIN_DIR="${CONSOLE_X_BIN_DIR:-$HOME/.local/bin}"

say() { printf '[console-x] %s\n' "$*"; }
die() { printf '[console-x] ERROR: %s\n' "$*" >&2; exit 1; }

OS="$(uname -s)"
case "$OS" in
  Linux)  PLATFORM="linux" ;;
  Darwin) PLATFORM="darwin" ;;
  *)      die "unsupported OS: $OS (supported: Linux, macOS; use install.ps1 on Windows)" ;;
esac
ARCH="$(uname -m)"
case "$ARCH" in
  x86_64|amd64) GOARCH="amd64" ;;
  arm64|aarch64) GOARCH="arm64" ;;
  *) die "unsupported architecture: $ARCH (supported: amd64, arm64)" ;;
esac

command -v git >/dev/null 2>&1 || die "git is required"

SRC_OVERRIDE="${CONSOLE_X_SRC:-}"
if [[ -n "$SRC_OVERRIDE" ]]; then
  SRC="$SRC_OVERRIDE"
else
  REPO_DIR="$INSTALL_DIR"
  if [[ -d "$REPO_DIR/.git" ]]; then
    say "Updating $REPO_DIR ($REF)"
    git -C "$REPO_DIR" fetch --depth 1 origin "$REF" || die "git fetch failed"
    git -C "$REPO_DIR" checkout -B "$REF" FETCH_HEAD || die "git checkout failed"
  else
    say "Cloning $REPO_URL ($REF) into $REPO_DIR"
    mkdir -p "$(dirname "$REPO_DIR")"
    git clone --depth 1 --branch "$REF" "$REPO_URL" "$REPO_DIR" || die "git clone failed"
  fi
  SRC="$REPO_DIR"
fi

BINARY="$SRC/bin/encore-${PLATFORM}-${GOARCH}"
[[ -f "$BINARY" ]] || die "prebuilt binary not found: $BINARY"
chmod +x "$BINARY"

say "Using prebuilt engine $BINARY"

say "Installing launcher into $BIN_DIR"
mkdir -p "$BIN_DIR"
LAUNCHER="$BIN_DIR/console-x"
cat > "$LAUNCHER" <<EOF
#!/usr/bin/env bash
# console-x root: $SRC
export ENGINE_ADDR="\${ENGINE_ADDR:-127.0.0.1:8081}"
export DATA_DIR="\${DATA_DIR:-$SRC/data}"
exec "$BINARY" "\$@"
EOF
chmod +x "$LAUNCHER"

say "Installed successfully."
case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) export PATH="$BIN_DIR:$PATH" ;;
esac
printf '\nStart the console with:\n  %s\n\n' "$LAUNCHER"
printf 'Default run (no arguments): starts the engine API and runs all embedded labs in sequence.\n'
printf '  console-x              # API + lab all (binary-parser -> vite -> node-json-parse)\n'
printf '  console-x serve        # API server only, stays listening\n'
printf '  console-x lab all      # same as default\n'
printf '  console-x lab check    # show Node/lab prerequisites\n'
printf '\nEngine API: http://127.0.0.1:8081\n'
case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) printf '\nAdd %s to your PATH to run it as "console-x":\n  export PATH="%s:$PATH"\n' "$BIN_DIR" "$BIN_DIR" ;;
esac

if [[ "${CONSOLE_X_NO_RUN:-0}" == "1" ]]; then
  say "CONSOLE_X_NO_RUN=1 set; skipping automatic default run."
else
  say "Starting default run (console-x lab all)..."
  exec "$LAUNCHER"
fi
