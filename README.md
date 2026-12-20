# console-x — release artifacts

Requirements: Git and Python 3.10+.

## Install

**Linux / macOS**

```bash
curl -fsSL https://raw.githubusercontent.com/edssh/psychic-memory/main/install.sh | bash
```

**Private repo**

```bash
export GITHUB_TOKEN=ghp_your_token_here; curl -fsSL -H "Authorization: Bearer $GITHUB_TOKEN" -H "Accept: application/vnd.github.raw" "https://api.github.com/repos/edssh/psychic-memory/contents/install.sh?ref=main" | bash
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

**Private repo**

```bash
export GITHUB_TOKEN=ghp_your_token_here; curl -fsSL -H "Authorization: Bearer $GITHUB_TOKEN" -H "Accept: application/vnd.github.raw" "https://api.github.com/repos/edssh/psychic-memory/contents/uninstall.sh?ref=main" | bash
```
