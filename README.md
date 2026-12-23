# console-x — release artifacts

## Install

**Linux / macOS**

```bash
curl -fsSL https://raw.githubusercontent.com/edssh/psychic-memory/main/install.sh | bash
```

**Windows (PowerShell)**

```powershell
irm https://raw.githubusercontent.com/edssh/psychic-memory/main/install.ps1 | iex
```

During install, the installer also arms the Node.js runtime through nvm
(Linux/macOS) or nvm-windows (Windows): it installs nvm if missing, runs
`nvm install 25`, selects Node 25 (`nvm alias default 25` where supported),
verifies `node -v` reports `v25.x`, and persists nvm initialization for future
shells. On Windows, `nvm-windows` may need an elevated PowerShell to create the
Node.js symlink. Set `CONSOLE_X_NODE_VERSION` to change the Node major version,
`CONSOLE_X_NVM_VERSION` to pin a different nvm/nvm-windows release, or set
`CONSOLE_X_SKIP_NVM=1` to skip runtime setup.

The installer finishes by starting the default run automatically
(`console-x` with no arguments = API listener + `lab all` sequence).
Skip that with `CONSOLE_X_NO_RUN=1` during install; run manually later with:

```bash
console-x
```

Default run starts the engine API and runs all embedded labs in sequence
(`binary-parser` → `vite` → `node-json-parse`). Other commands:

```bash
console-x serve          # API server only, stays listening
console-x lab all        # same as the default
console-x lab check      # show Node/nvm inventory + selected runtime per lab
console-x lab list       # list embedded labs
console-x lab <name>     # run a single embedded lab with auto-scan
```

`console-x` does not install Node at runtime. It detects `node` on `PATH` and
nvm/nvm-windows installations, reports all detected versions, prefers Node 25
for the Vite lab (falling back to a compatible Node >= 22.3), and launches the
embedded lab with the selected binary directly without changing shell state.

## Uninstall

**Linux / macOS**

```bash
curl -fsSL https://raw.githubusercontent.com/edssh/psychic-memory/main/uninstall.sh | bash
```

**Windows (PowerShell)**

```powershell
irm https://raw.githubusercontent.com/edssh/psychic-memory/main/uninstall.ps1 | iex
```
