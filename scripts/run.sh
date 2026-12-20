#!/usr/bin/env bash
# Starts the prebuilt console-x engine and the FastAPI front-end together.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

OS="$(uname -s)"
case "$OS" in
  Linux)  PLATFORM="linux" ;;
  Darwin) PLATFORM="darwin" ;;
  *)      echo "[console-x] ERROR: unsupported OS: $OS" >&2; exit 1 ;;
esac
ARCH="$(uname -m)"
case "$ARCH" in
  x86_64|amd64) GOARCH="amd64" ;;
  arm64|aarch64) GOARCH="arm64" ;;
  *) echo "[console-x] ERROR: unsupported architecture: $ARCH" >&2; exit 1 ;;
esac

ENGINE_BIN="$ROOT/bin/encore-${PLATFORM}-${GOARCH}"
[[ -x "$ENGINE_BIN" ]] || { echo "[console-x] ERROR: engine binary not found: $ENGINE_BIN" >&2; exit 1; }

if [[ -n "${PYTHON_BIN:-}" && -x "$PYTHON_BIN" ]]; then
  PY="$PYTHON_BIN"
elif [[ -x "$ROOT/frontend/.venv/bin/python" ]]; then
  PY="$ROOT/frontend/.venv/bin/python"
else
  PY="$(command -v python3 || true)"
fi
[[ -n "${PY:-}" ]] || { echo "[console-x] ERROR: Python 3.10+ is required" >&2; exit 1; }

ENGINE_ADDR="${ENGINE_ADDR:-127.0.0.1:8081}"
FRONTEND_HOST="${FRONTEND_HOST:-127.0.0.1}"
FRONTEND_PORT="${FRONTEND_PORT:-8080}"
DATA_DIR="${DATA_DIR:-$ROOT/data}"
ENGINE_URL="${ENGINE_URL:-http://${ENGINE_ADDR}}"

mkdir -p "$DATA_DIR"

cleanup() {
  if [[ -n "${ENGINE_PID:-}" ]] && kill -0 "$ENGINE_PID" 2>/dev/null; then
    kill "$ENGINE_PID" 2>/dev/null || true
    wait "$ENGINE_PID" 2>/dev/null || true
  fi
  if [[ -n "${FRONTEND_PID:-}" ]] && kill -0 "$FRONTEND_PID" 2>/dev/null; then
    kill "$FRONTEND_PID" 2>/dev/null || true
    wait "$FRONTEND_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT INT TERM

echo "[console-x] Starting engine on http://${ENGINE_ADDR} (data: ${DATA_DIR})"
ENGINE_ADDR="$ENGINE_ADDR" DATA_DIR="$DATA_DIR" "$ENGINE_BIN" &
ENGINE_PID=$!

echo "[console-x] Starting front-end on http://${FRONTEND_HOST}:${FRONTEND_PORT}"
ENGINE_URL="$ENGINE_URL" FRONTEND_HOST="$FRONTEND_HOST" FRONTEND_PORT="$FRONTEND_PORT" \
  "$PY" "$ROOT/frontend/app.py" &
FRONTEND_PID=$!

echo
echo "Dashboard ready: http://${FRONTEND_HOST}:${FRONTEND_PORT}"
echo "Press Ctrl+C to stop both processes."

while kill -0 "$ENGINE_PID" 2>/dev/null && kill -0 "$FRONTEND_PID" 2>/dev/null; do
  sleep 1
done
