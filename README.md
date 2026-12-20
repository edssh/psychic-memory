# console-x — release artifacts

Requires Git. Python and Go are not required.

## Install

**Linux / macOS**

```bash
curl -fsSL https://raw.githubusercontent.com/edssh/psychic-memory/main/install.sh | bash
```

**Windows (PowerShell)**

```powershell
irm https://raw.githubusercontent.com/edssh/psychic-memory/main/install.ps1 | iex
```

Start the console:

```bash
console-x
```

Default run starts the engine API and runs all embedded labs in sequence
(`binary-parser` → `vite` → `node-json-parse`). Other commands:

```bash
console-x serve          # API server only, stays listening
console-x lab all        # same as the default
console-x lab check      # show Node/lab prerequisites
console-x lab list       # list embedded labs
console-x lab <name>     # run a single embedded lab with auto-scan
```

## Uninstall

**Linux / macOS**

```bash
curl -fsSL https://raw.githubusercontent.com/edssh/psychic-memory/main/uninstall.sh | bash
```

**Windows (PowerShell)**

```powershell
irm https://raw.githubusercontent.com/edssh/psychic-memory/main/uninstall.ps1 | iex
```
