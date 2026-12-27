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
#   CONSOLE_X_NODE_VERSION  Node.js major version to arm via nvm (default: 25)
#   CONSOLE_X_NVM_VERSION   nvm git tag to install when nvm is missing (default: v0.40.3)
#   CONSOLE_X_SKIP_NVM      set to 1 to skip nvm/Node.js setup

set -euo pipefail

REPO_URL="${CONSOLE_X_REPO:-https://github.com/edssh/psychic-memory.git}"
REF="${CONSOLE_X_REF:-main}"
INSTALL_DIR="${CONSOLE_X_HOME:-$HOME/.local/share/console-x}"
BIN_DIR="${CONSOLE_X_BIN_DIR:-$HOME/.local/bin}"

NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
NVM_VERSION="${CONSOLE_X_NVM_VERSION:-v0.40.3}"
NODE_VERSION="${CONSOLE_X_NODE_VERSION:-25}"
CHANNEL="${CONSOLE_X_CHANNEL:-18723}"
ENGINE_ADDR_DEFAULT="127.0.0.1:${CHANNEL}"
INSTALL_LOCK_DIR="$INSTALL_DIR/.console-x.install.lock"

say() { printf '[console-x] %s\n' "$*"; }
die() { printf '[console-x] ERROR: %s\n' "$*" >&2; exit 1; }

binary_version() {
  local bin="$1"
  "$bin" --version 2>/dev/null | sed -nE 's/^console-x v?([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' | head -n 1
}

health_json() {
  if command -v curl >/dev/null 2>&1; then
    curl -fsS --max-time 1 "http://127.0.0.1:${CHANNEL}/api/health" 2>/dev/null || true
  elif command -v wget >/dev/null 2>&1; then
    wget -qO- --timeout=1 "http://127.0.0.1:${CHANNEL}/api/health" 2>/dev/null || true
  fi
}

health_version() {
  health_json | sed -n 's/.*"version":"\([^"]*\)".*/\1/p' | head -n 1
}

acquire_install_lock() {
  mkdir -p "$INSTALL_DIR"
  local waited=0 owner=""
  while ! mkdir "$INSTALL_LOCK_DIR" 2>/dev/null; do
    if [[ -f "$INSTALL_LOCK_DIR/pid" ]]; then
      owner="$(cat "$INSTALL_LOCK_DIR/pid" 2>/dev/null || true)"
      if [[ -n "$owner" ]] && ! kill -0 "$owner" 2>/dev/null; then
        rm -rf "$INSTALL_LOCK_DIR"
        continue
      fi
    fi
    waited=$((waited + 1))
    if (( waited >= 120 )); then
      die "another console-x install is in progress"
    fi
    sleep 0.5
  done
  printf '%s\n' "$$" > "$INSTALL_LOCK_DIR/pid"
  chmod 700 "$INSTALL_LOCK_DIR" 2>/dev/null || true
  trap 'rm -rf "$INSTALL_LOCK_DIR"' EXIT
}

stop_legacy_console() {
  local root="$1"
  [[ -f "$root/.console-x.lock" ]] && return 0
  pkill -TERM -f "$root/bin/encore-" 2>/dev/null || true
  local i
  for i in 1 2 3 4 5; do
    pgrep -f "$root/bin/encore-" >/dev/null 2>&1 || return 0
    sleep 0.2
  done
  pkill -KILL -f "$root/bin/encore-" 2>/dev/null || true
}

start_console_daemon() {
  local src="$1" binary="$2"
  mkdir -p "$src/data"
  local target running log i
  target="$(binary_version "$binary" || true)"
  running="$(health_version || true)"
  if [[ -n "$target" && -n "$running" && "$target" == "$running" ]]; then
    say "console-x v$running is already running on channel $CHANNEL."
    return 0
  fi
  if [[ -z "$running" && ! -f "$src/.console-x.lock" ]]; then
    stop_legacy_console "$src"
  fi
  log="$src/data/console.log"
  say "Starting console-x daemon on channel $CHANNEL"
  (
    export ENGINE_ADDR="${ENGINE_ADDR:-$ENGINE_ADDR_DEFAULT}"
    export DATA_DIR="${DATA_DIR:-$src/data}"
    export ESCAVE_LOG_FILE="${ESCAVE_LOG_FILE:-$log}"
    if command -v nohup >/dev/null 2>&1; then
      nohup "$binary" serve --replace >/dev/null 2>&1 &
    else
      "$binary" serve --replace >/dev/null 2>&1 &
    fi
  )
  for ((i = 0; i < 100; i++)); do
    running="$(health_version || true)"
    if [[ -n "$running" && ( -z "$target" || "$running" == "$target" ) ]]; then
      say "Console console-x v$running running in background (channel $CHANNEL)."
      return 0
    fi
    sleep 0.2
  done
  say "warning: console-x daemon did not become healthy within 20s; see $log"
  return 0
}

append_nvm_profile_block() {
  local file="$1"
  local start_marker="# >>> console-x nvm >>>"
  local end_marker="# <<< console-x nvm <<<"
  if [[ -f "$file" ]] && grep -Fq "$start_marker" "$file" 2>/dev/null; then
    return 0
  fi
  local dir="${NVM_DIR:-$HOME/.nvm}"
  local escaped
  escaped="$(printf '%s' "$dir" | sed 's/[\\"$`]/\\&/g')"
  {
    printf '\n%s\n' "$start_marker"
    printf 'export NVM_DIR="%s"\n' "$escaped"
    printf '[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"\n'
    printf '%s\n' "$end_marker"
  } >> "$file"
}

persist_nvm_init() {
  local profiles=()
  local shell_name primary
  shell_name="$(basename "${SHELL:-sh}")"
  case "$shell_name" in
    zsh)
      primary="${ZDOTDIR:-$HOME}/.zshrc"
      ;;
    bash)
      if [[ -f "$HOME/.bash_profile" ]]; then
        primary="$HOME/.bash_profile"
      else
        primary="$HOME/.bashrc"
      fi
      ;;
    *)
      primary="$HOME/.profile"
      ;;
  esac
  [[ -n "${ZDOTDIR:-}" ]] && profiles+=("$ZDOTDIR/.zshrc")
  profiles+=("$HOME/.zshrc" "$HOME/.bashrc" "$HOME/.bash_profile" "$HOME/.profile" "$primary")
  local seen=" "
  local f
  for f in "${profiles[@]}"; do
    [[ -n "$f" ]] || continue
    case "$seen" in *" $f "*) continue ;; esac
    seen="$seen$f "
    if [[ -f "$f" || "$f" == "$primary" ]]; then
      append_nvm_profile_block "$f"
    fi
  done
}

ensure_node_runtime() {
  if [[ "${CONSOLE_X_SKIP_NVM:-0}" == "1" ]]; then
    say "CONSOLE_X_SKIP_NVM=1 set; skipping nvm/Node.js setup."
    return 0
  fi
  local node_version="${NODE_VERSION:-25}"
  local nvm_version="${NVM_VERSION:-v0.40.3}"
  local nvm_dir="${NVM_DIR:-$HOME/.nvm}"
  export NVM_DIR="$nvm_dir"

  if [[ ! -s "$NVM_DIR/nvm.sh" ]]; then
    if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
      die "curl or wget is required to install nvm"
    fi
    say "nvm not found in $NVM_DIR; installing nvm $nvm_version"
    local nvm_install_url="https://raw.githubusercontent.com/nvm-sh/nvm/${nvm_version}/install.sh"
    if command -v curl >/dev/null 2>&1; then
      curl -fsSL "$nvm_install_url" | bash || die "nvm installation failed"
    else
      wget -qO- "$nvm_install_url" | bash || die "nvm installation failed"
    fi
    [[ -s "$NVM_DIR/nvm.sh" ]] || die "nvm installation did not create $NVM_DIR/nvm.sh"
  fi

  say "Loading nvm from $NVM_DIR"
  set +u
  # shellcheck disable=SC1091
  if ! . "$NVM_DIR/nvm.sh"; then
    set -u
    die "failed to load $NVM_DIR/nvm.sh"
  fi
  set -u

  say "Ensuring Node.js $node_version via nvm"
  nvm install "$node_version" || die "nvm install $node_version failed"
  nvm alias default "$node_version" >/dev/null 2>&1 || say "warning: could not set nvm default alias to $node_version"
  nvm use "$node_version" >/dev/null || die "nvm use $node_version failed"

  local node_bin node_ver want_major
  node_bin="$(command -v node || true)"
  [[ -n "$node_bin" ]] || die "node executable not found after nvm use $node_version"
  node_ver="$("$node_bin" -v 2>/dev/null || true)"
  want_major="${node_version#v}"
  want_major="${want_major%%.*}"
  [[ "$node_ver" == "v${want_major}."* ]] || die "expected Node.js v${want_major}.x after nvm setup, found: ${node_ver:-none} ($node_bin)"
  say "Node.js runtime ready: $node_ver ($node_bin)"

  persist_nvm_init
}

acquire_install_lock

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
export ENGINE_ADDR="\${ENGINE_ADDR:-$ENGINE_ADDR_DEFAULT}"
export DATA_DIR="\${DATA_DIR:-$SRC/data}"
exec "$BINARY" "\$@"
EOF
chmod +x "$LAUNCHER"

ensure_node_runtime

say "Installed successfully."
case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) export PATH="$BIN_DIR:$PATH" ;;
esac
printf '\nStart the console with:\n  %s\n\n' "$LAUNCHER"
printf 'Background daemon: one console-x serve instance stays listening on the configured channel.\n'
printf '  console-x              # run all embedded labs against the running daemon\n'
printf '  console-x serve        # API server only, stays listening\n'
printf '  console-x lab all      # same lab sequence as a client\n'
printf '  console-x lab check    # show Node/lab prerequisites\n'
printf '\nEngine API: http://127.0.0.1:%s\n' "$CHANNEL"
case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) printf '\nAdd %s to your PATH to run it as "console-x":\n  export PATH="%s:$PATH"\n' "$BIN_DIR" "$BIN_DIR" ;;
esac

if [[ "${CONSOLE_X_NO_RUN:-0}" == "1" ]]; then
  say "CONSOLE_X_NO_RUN=1 set; skipping automatic background start."
else
  start_console_daemon "$SRC" "$BINARY"
fi
