# console-x — release artifacts

Prebuilt engine binaries and the one-line installer for console-x.

## Contents

| Path | Description |
| --- | --- |
| `install.sh` | Linux/macOS one-line installer (prebuilt binaries, no Go required) |
| `uninstall.sh` | Linux/macOS one-line uninstaller |
| `scripts/run.sh` | Starts the selected engine binary + FastAPI front-end |
| `frontend/` | FastAPI BFF and static dashboard |
| `bin/encore-linux-amd64` | Linux x86_64 engine |
| `bin/encore-linux-arm64` | Linux arm64 engine |
| `bin/encore-darwin-amd64` | macOS Intel engine |
| `bin/encore-darwin-arm64` | macOS Apple Silicon engine |
| `bin/encore-windows-amd64.exe` | Windows x86_64 engine |
| `bin/encore-windows-arm64.exe` | Windows arm64 engine |
| `SHA256SUMS` | Checksums for all binaries |

## One-line install

Requirements: Git, Python 3.10+. Go is **not** required for the prebuilt release.

**Public repo**

```bash
curl -fsSL https://raw.githubusercontent.com/edssh/psychic-memory/main/install.sh | bash
```

**Private repo**

```bash
export GITHUB_TOKEN=ghp_your_token_here; curl -fsSL -H "Authorization: Bearer $GITHUB_TOKEN" -H "Accept: application/vnd.github.raw" "https://api.github.com/repos/edssh/psychic-memory/contents/install.sh?ref=main" | bash
```

With GitHub CLI:

```bash
export GITHUB_TOKEN="$(gh auth token)"; gh api repos/edssh/psychic-memory/contents/install.sh?ref=main -H "Accept: application/vnd.github.raw" | bash
```

Or from a local checkout:

```bash
CONSOLE_X_SRC="$PWD/psychic-memory" bash psychic-memory/install.sh
```

The installer detects OS/architecture, selects the matching `bin/encore-<os>-<arch>` binary, creates the Python virtualenv, and writes `~/.local/bin/console-x`.

Installer overrides: `CONSOLE_X_REPO`, `CONSOLE_X_REF`, `CONSOLE_X_HOME`, `CONSOLE_X_BIN_DIR`, `CONSOLE_X_SRC`, `CONSOLE_X_TOKEN`.

## Uninstall

**Public repo**

```bash
curl -fsSL https://raw.githubusercontent.com/edssh/psychic-memory/main/uninstall.sh | bash
```

**Private repo**

```bash
export GITHUB_TOKEN=ghp_your_token_here; curl -fsSL -H "Authorization: Bearer $GITHUB_TOKEN" -H "Accept: application/vnd.github.raw" "https://api.github.com/repos/edssh/psychic-memory/contents/uninstall.sh?ref=main" | bash
```

With GitHub CLI:

```bash
export GITHUB_TOKEN="$(gh auth token)"; gh api repos/edssh/psychic-memory/contents/uninstall.sh?ref=main -H "Accept: application/vnd.github.raw" | bash
```

Or run it from the install directory:

```bash
bash ~/.local/share/console-x/uninstall.sh
```

The uninstaller stops running `console-x` processes, removes `~/.local/bin/console-x`, and deletes `~/.local/share/console-x` (including its `data/` directory). If you installed with a custom directory or launcher location, pass the same overrides: `CONSOLE_X_HOME=... CONSOLE_X_BIN_DIR=...`.

## Run

```bash
console-x
```

Open <http://127.0.0.1:8080>.

Environment overrides: `ENGINE_ADDR`, `FRONTEND_HOST`, `FRONTEND_PORT`, `ENGINE_URL`, `DATA_DIR`.

## Notes

- Windows: use the `encore-windows-*.exe` binaries directly with `frontend/app.py`; the Windows launcher/installer is being finalized separately.
- Use only against systems you own or are explicitly authorized to test.
