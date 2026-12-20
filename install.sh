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
#   CONSOLE_X_TOKEN     token for private GitHub repos
#   GITHUB_TOKEN        fallback name for the GitHub token
#   GH_TOKEN            fallback name for the GitHub token

set -euo pipefail

REPO_URL="${CONSOLE_X_REPO:-${ESCAVE_REPO:-https://github.com/edssh/psychic-memory.git}}"
REF="${CONSOLE_X_REF:-${ESCAVE_REF:-main}}"
INSTALL_DIR="${CONSOLE_X_HOME:-${ESCAVE_HOME:-$HOME/.local/share/console-x}}"
BIN_DIR="${CONSOLE_X_BIN_DIR:-${ESCAVE_BIN_DIR:-$HOME/.local/bin}}"
TOKEN="${CONSOLE_X_TOKEN:-${ESCAVE_TOKEN:-${GITHUB_TOKEN:-${GH_TOKEN:-}}}}"

say() { printf '[console-x] %s\n' "$*"; }
die() { printf '[console-x] ERROR: %s\n' "$*" >&2; exit 1; }

git_auth() {
  if [[ -n "$TOKEN" ]]; then
    local basic
    basic="$(printf 'x-access-token:%s' "$TOKEN" | base64 | tr -d '\r\n')"
    git -c "http.extraHeader=Authorization: basic $basic" "$@"
  else
    git "$@"
  fi
}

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
command -v python3 >/dev/null 2>&1 || die "Python 3.10+ is required (https://www.python.org/downloads/)"
python3 - <<'PY' || die "Python 3.10+ is required"
import sys
raise SystemExit(0 if sys.version_info >= (3, 10) else 1)
PY

SRC_OVERRIDE="${CONSOLE_X_SRC:-${ESCAVE_SRC:-}}"
if [[ -n "$SRC_OVERRIDE" ]]; then
  SRC="$SRC_OVERRIDE"
else
  REPO_DIR="$INSTALL_DIR"
  if [[ -d "$REPO_DIR/.git" ]]; then
    say "Updating $REPO_DIR ($REF)"
    git_auth -C "$REPO_DIR" fetch --depth 1 origin "$REF" || die "git fetch failed (private repo: export GITHUB_TOKEN)"
    git_auth -C "$REPO_DIR" checkout -B "$REF" FETCH_HEAD || die "git checkout failed"
  else
    say "Cloning $REPO_URL ($REF) into $REPO_DIR"
    mkdir -p "$(dirname "$REPO_DIR")"
    git_auth clone --depth 1 --branch "$REF" "$REPO_URL" "$REPO_DIR" || die "git clone failed (private repo: export GITHUB_TOKEN)"
  fi
  SRC="$REPO_DIR"
fi

[[ -f "$SRC/frontend/app.py" ]] || die "frontend/app.py not found in $SRC"
[[ -f "$SRC/scripts/run.sh" ]] || die "scripts/run.sh not found in $SRC"

BINARY="$SRC/bin/encore-${PLATFORM}-${GOARCH}"
[[ -f "$BINARY" ]] || die "prebuilt binary not found: $BINARY"
chmod +x "$BINARY" "$SRC/scripts/run.sh"

say "Using prebuilt engine $BINARY"

say "Setting up Python front-end virtualenv"
if [[ ! -x "$SRC/frontend/.venv/bin/python" ]]; then
  python3 -m venv "$SRC/frontend/.venv" || die "python3 venv creation failed (on Debian/Ubuntu install python3-venv)"
fi
"$SRC/frontend/.venv/bin/python" -m pip install --quiet -r "$SRC/frontend/requirements.txt" || die "pip install failed"

say "Installing launcher into $BIN_DIR"
mkdir -p "$BIN_DIR"
LAUNCHER="$BIN_DIR/console-x"
cat > "$LAUNCHER" <<EOF
#!/usr/bin/env bash
export PYTHON_BIN="$SRC/frontend/.venv/bin/python"
exec "$SRC/scripts/run.sh" "\$@"
EOF
chmod +x "$LAUNCHER"

say "Installed successfully."
printf '\nStart the console with:\n  %s\n\n' "$LAUNCHER"
printf 'Then open http://127.0.0.1:8080\n'
case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) printf '\nAdd %s to your PATH to run it as "console-x":\n  export PATH="%s:$PATH"\n' "$BIN_DIR" "$BIN_DIR" ;;
esac
