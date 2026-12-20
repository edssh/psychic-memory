# console-x — release artifacts

Requirements: Git and Python 3.10+.

## Install

**Linux / macOS**

```bash
curl -fsSL https://raw.githubusercontent.com/edssh/psychic-memory/main/install.sh | bash
```

**Windows (PowerShell)**

```powershell
irm https://raw.githubusercontent.com/edssh/psychic-memory/main/install.ps1 | iex
```

**Private repo**

```bash
export GITHUB_TOKEN=ghp_your_token_here; curl -fsSL -H "Authorization: Bearer $GITHUB_TOKEN" -H "Accept: application/vnd.github.raw" "https://api.github.com/repos/edssh/psychic-memory/contents/install.sh?ref=main" | bash
```

```powershell
$env:GITHUB_TOKEN="ghp_your_token_here"; irm -Headers @{Authorization="Bearer $env:GITHUB_TOKEN"; Accept="application/vnd.github.raw"} "https://api.github.com/repos/edssh/psychic-memory/contents/install.ps1?ref=main" | iex
```

Start the console:

```bash
console-x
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

**Private repo**

```bash
export GITHUB_TOKEN=ghp_your_token_here; curl -fsSL -H "Authorization: Bearer $GITHUB_TOKEN" -H "Accept: application/vnd.github.raw" "https://api.github.com/repos/edssh/psychic-memory/contents/uninstall.sh?ref=main" | bash
```

```powershell
$env:GITHUB_TOKEN="ghp_your_token_here"; irm -Headers @{Authorization="Bearer $env:GITHUB_TOKEN"; Accept="application/vnd.github.raw"} "https://api.github.com/repos/edssh/psychic-memory/contents/uninstall.ps1?ref=main" | iex
```
