# One-line installer for console-x on Windows (prebuilt binaries).
#
# Usage (PowerShell):
#   irm https://raw.githubusercontent.com/edssh/psychic-memory/main/install.ps1 | iex
#
# Optional environment overrides:
#   CONSOLE_X_REPO, CONSOLE_X_REF, CONSOLE_X_HOME, CONSOLE_X_BIN_DIR,
#   CONSOLE_X_SRC.

$ErrorActionPreference = 'Stop'

function Say([string]$Message) { Write-Host "[console-x] $Message" }
function Die([string]$Message) { throw "[console-x] ERROR: $Message" }

$RepoUrl = if ($env:CONSOLE_X_REPO) { $env:CONSOLE_X_REPO } else { 'https://github.com/edssh/psychic-memory.git' }
$Ref = if ($env:CONSOLE_X_REF) { $env:CONSOLE_X_REF } else { 'main' }
$LocalAppData = if ($env:LOCALAPPDATA) { $env:LOCALAPPDATA } else { Join-Path $HOME 'AppData\Local' }
$InstallDir = if ($env:CONSOLE_X_HOME) { $env:CONSOLE_X_HOME } else { Join-Path $LocalAppData 'console-x' }
$LauncherDir = if ($env:CONSOLE_X_BIN_DIR) { $env:CONSOLE_X_BIN_DIR } else { Join-Path $InstallDir 'bin' }
$SrcOverride = if ($env:CONSOLE_X_SRC) { $env:CONSOLE_X_SRC } else { '' }

$ArchRaw = if ($env:PROCESSOR_ARCHITECTURE) { $env:PROCESSOR_ARCHITECTURE } else { '' }
if (($ArchRaw -eq 'x86' -or -not $ArchRaw) -and $env:PROCESSOR_ARCHITEW6432) { $ArchRaw = $env:PROCESSOR_ARCHITEW6432 }
if (-not $ArchRaw) { try { $ArchRaw = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString() } catch { $ArchRaw = '' } }
switch ($ArchRaw.ToUpperInvariant()) {
    'AMD64' { $Arch = 'amd64' }
    'ARM64' { $Arch = 'arm64' }
    default { Die "unsupported architecture: $ArchRaw (supported: amd64, arm64)" }
}

if (-not (Get-Command 'git' -ErrorAction SilentlyContinue)) {
    Die 'git is required. Install it and re-run the installer.'
}

function Invoke-Git([string[]]$GitArgs) {
    & git @GitArgs
    if ($LASTEXITCODE -ne 0) { Die 'git command failed' }
}

if ($SrcOverride) {
    $Src = $SrcOverride
} else {
    $RepoDir = $InstallDir
    if (Test-Path (Join-Path $RepoDir '.git')) {
        Say "Updating $RepoDir ($Ref)"
        Invoke-Git @('-C', $RepoDir, 'fetch', '--depth', '1', 'origin', $Ref)
        Invoke-Git @('-C', $RepoDir, 'checkout', '-B', $Ref, 'FETCH_HEAD')
    } else {
        Say "Cloning $RepoUrl ($Ref) into $RepoDir"
        $parent = Split-Path -Parent $RepoDir
        if ($parent) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
        Invoke-Git @('clone', '--depth', '1', '--branch', $Ref, $RepoUrl, $RepoDir)
    }
    $Src = $RepoDir
}

$Binary = Join-Path $Src "bin\encore-windows-$Arch.exe"
if (-not (Test-Path $Binary)) { Die "prebuilt binary not found: $Binary" }

Say "Using prebuilt engine $Binary"
Say "Installing launcher into $LauncherDir"
New-Item -ItemType Directory -Force -Path $LauncherDir | Out-Null
$Launcher = Join-Path $LauncherDir 'console-x.cmd'
$content = "@echo off`r`nif not defined ENGINE_ADDR set `"ENGINE_ADDR=127.0.0.1:8081`"`r`nif not defined DATA_DIR set `"DATA_DIR=$Src\data`"`r`n`"$Binary`" %*`r`n"
Set-Content -Path $Launcher -Value $content -Encoding ASCII

$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if (-not $userPath) { $userPath = '' }
$segments = $userPath -split ';' | Where-Object { $_ -and $_.TrimEnd('\') -ne $LauncherDir.TrimEnd('\') }
$newPath = if ($segments) { ($segments + $LauncherDir) -join ';' } else { $LauncherDir }
[Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
if (($env:Path -split ';') -notcontains $LauncherDir) { $env:Path = "$env:Path;$LauncherDir" }

Say 'Installed successfully.'
Write-Host ''
Write-Host 'Start the console with:'
Write-Host '  console-x'
Write-Host ''
Write-Host 'Default run (no arguments): starts the engine API and runs all embedded labs in sequence.'
Write-Host '  console-x              # API + lab all (binary-parser -> vite -> node-json-parse)'
Write-Host '  console-x serve        # API server only, stays listening'
Write-Host '  console-x lab all      # same as default'
Write-Host '  console-x lab check    # show Node/lab prerequisites'
Write-Host ''
Write-Host 'Engine API: http://127.0.0.1:8081'

if ($env:CONSOLE_X_NO_RUN -eq '1') {
    Say 'CONSOLE_X_NO_RUN=1 set; skipping automatic default run.'
} else {
    Say 'Starting default run (console-x lab all)...'
    & $Launcher
    exit $LASTEXITCODE
}
