# One-line installer for console-x on Windows (prebuilt binaries).
#
# Usage (PowerShell):
#   irm https://raw.githubusercontent.com/edssh/psychic-memory/main/install.ps1 | iex
#
# Optional environment overrides:
#   CONSOLE_X_REPO, CONSOLE_X_REF, CONSOLE_X_HOME, CONSOLE_X_BIN_DIR,
#   CONSOLE_X_SRC, CONSOLE_X_TOKEN / GITHUB_TOKEN / GH_TOKEN.

$ErrorActionPreference = 'Stop'

function Say([string]$Message) { Write-Host "[console-x] $Message" }
function Die([string]$Message) { throw "[console-x] ERROR: $Message" }

$RepoUrl = if ($env:CONSOLE_X_REPO) { $env:CONSOLE_X_REPO } elseif ($env:ESCAVE_REPO) { $env:ESCAVE_REPO } else { 'https://github.com/edssh/psychic-memory.git' }
$Ref = if ($env:CONSOLE_X_REF) { $env:CONSOLE_X_REF } elseif ($env:ESCAVE_REF) { $env:ESCAVE_REF } else { 'main' }
$Token = if ($env:CONSOLE_X_TOKEN) { $env:CONSOLE_X_TOKEN } elseif ($env:ESCAVE_TOKEN) { $env:ESCAVE_TOKEN } elseif ($env:GITHUB_TOKEN) { $env:GITHUB_TOKEN } elseif ($env:GH_TOKEN) { $env:GH_TOKEN } else { '' }
$LocalAppData = if ($env:LOCALAPPDATA) { $env:LOCALAPPDATA } else { Join-Path $HOME 'AppData\Local' }
$InstallDir = if ($env:CONSOLE_X_HOME) { $env:CONSOLE_X_HOME } elseif ($env:ESCAVE_HOME) { $env:ESCAVE_HOME } else { Join-Path $LocalAppData 'console-x' }
$LauncherDir = if ($env:CONSOLE_X_BIN_DIR) { $env:CONSOLE_X_BIN_DIR } elseif ($env:ESCAVE_BIN_DIR) { $env:ESCAVE_BIN_DIR } else { Join-Path $InstallDir 'bin' }
$SrcOverride = if ($env:CONSOLE_X_SRC) { $env:CONSOLE_X_SRC } elseif ($env:ESCAVE_SRC) { $env:ESCAVE_SRC } else { '' }

$ArchRaw = if ($env:PROCESSOR_ARCHITECTURE) { $env:PROCESSOR_ARCHITECTURE } else { '' }
if (($ArchRaw -eq 'x86' -or -not $ArchRaw) -and $env:PROCESSOR_ARCHITEW6432) { $ArchRaw = $env:PROCESSOR_ARCHITEW6432 }
if (-not $ArchRaw) { try { $ArchRaw = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString() } catch { $ArchRaw = '' } }
switch ($ArchRaw.ToUpperInvariant()) {
    'AMD64' { $Arch = 'amd64' }
    'ARM64' { $Arch = 'arm64' }
    default { Die "unsupported architecture: $ArchRaw (supported: amd64, arm64)" }
}

foreach ($cmd in @('git', 'python')) {
    if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) {
        Die "$cmd is required. Install it and re-run the installer."
    }
}
& python -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 10) else 1)"
if ($LASTEXITCODE -ne 0) { Die 'Python 3.10+ is required.' }

function Invoke-GitAuth([string[]]$GitArgs) {
    if ($Token) {
        $basic = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("x-access-token:$Token"))
        & git -c "http.extraHeader=Authorization: basic $basic" @GitArgs
    } else {
        & git @GitArgs
    }
    if ($LASTEXITCODE -ne 0) { Die "git command failed (private repo: set GITHUB_TOKEN)" }
}

if ($SrcOverride) {
    $Src = $SrcOverride
    if (-not (Test-Path (Join-Path $Src 'frontend\app.py'))) { Die "frontend\app.py not found in $Src" }
} else {
    $RepoDir = $InstallDir
    if (Test-Path (Join-Path $RepoDir '.git')) {
        Say "Updating $RepoDir ($Ref)"
        Invoke-GitAuth @('-C', $RepoDir, 'fetch', '--depth', '1', 'origin', $Ref)
        Invoke-GitAuth @('-C', $RepoDir, 'checkout', '-B', $Ref, 'FETCH_HEAD')
    } else {
        Say "Cloning $RepoUrl ($Ref) into $RepoDir"
        $parent = Split-Path -Parent $RepoDir
        if ($parent) { New-Item -ItemType Directory -Force -Path $parent | Out-Null }
        Invoke-GitAuth @('clone', '--depth', '1', '--branch', $Ref, $RepoUrl, $RepoDir)
    }
    $Src = $RepoDir
    if (-not (Test-Path (Join-Path $Src 'frontend\app.py')) -and (Test-Path (Join-Path $Src 'example_1\frontend\app.py'))) {
        $Src = Join-Path $Src 'example_1'
    }
}

$Binary = Join-Path $Src "bin\encore-windows-$Arch.exe"
if (-not (Test-Path $Binary)) { Die "prebuilt binary not found: $Binary" }
$RunPs1 = Join-Path $Src 'scripts\run.ps1'
if (-not (Test-Path $RunPs1)) { Die "scripts\run.ps1 not found in $Src" }

Say "Using prebuilt engine $Binary"
Say 'Setting up Python front-end virtualenv'
$VenvPython = Join-Path $Src 'frontend\.venv\Scripts\python.exe'
if (-not (Test-Path $VenvPython)) {
    & python -m venv (Join-Path $Src 'frontend\.venv')
    if ($LASTEXITCODE -ne 0) { Die 'python -m venv failed' }
}
& $VenvPython -m pip install --quiet -r (Join-Path $Src 'frontend\requirements.txt')
if ($LASTEXITCODE -ne 0) { Die 'pip install failed' }

Say "Installing launcher into $LauncherDir"
New-Item -ItemType Directory -Force -Path $LauncherDir | Out-Null
$Launcher = Join-Path $LauncherDir 'console-x.cmd'
$content = "@echo off`r`npowershell -NoProfile -ExecutionPolicy Bypass -File `"$RunPs1`" %*`r`n"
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
Write-Host 'Then open http://127.0.0.1:8080'
