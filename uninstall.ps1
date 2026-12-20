# One-line uninstaller for console-x on Windows.
#
# Usage (PowerShell):
#   irm https://raw.githubusercontent.com/edssh/psychic-memory/main/uninstall.ps1 | iex
#
# Optional environment overrides:
#   CONSOLE_X_HOME, CONSOLE_X_BIN_DIR.

$ErrorActionPreference = 'Stop'

function Say([string]$Message) { Write-Host "[console-x] $Message" }
function Die([string]$Message) { throw "[console-x] ERROR: $Message" }

$LocalAppData = if ($env:LOCALAPPDATA) { $env:LOCALAPPDATA } else { Join-Path $HOME 'AppData\Local' }
$InstallDir = if ($env:CONSOLE_X_HOME) { $env:CONSOLE_X_HOME } else { Join-Path $LocalAppData 'console-x' }
$LauncherDir = if ($env:CONSOLE_X_BIN_DIR) { $env:CONSOLE_X_BIN_DIR } else { Join-Path $InstallDir 'bin' }
$Launcher = Join-Path $LauncherDir 'console-x.cmd'

$full = [IO.Path]::GetFullPath($InstallDir).TrimEnd('\')
$root = [IO.Path]::GetPathRoot($full).TrimEnd('\')
$profilePath = if ($env:USERPROFILE) { [IO.Path]::GetFullPath($env:USERPROFILE).TrimEnd('\') } else { '' }
if (-not $full -or $full -eq $root -or ($profilePath -and $full -eq $profilePath)) {
    Die "refusing to remove unsafe install path: $InstallDir"
}

Say 'Stopping running console-x processes'
$procs = Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object {
    $_.CommandLine -and $_.CommandLine -like "*$InstallDir*bin\encore-windows-*"
}
foreach ($proc in $procs) {
    Stop-Process -Id $proc.ProcessId -Force -ErrorAction SilentlyContinue
}

if (Test-Path $Launcher) {
    Remove-Item -Force -Path $Launcher
    Say "Removed launcher $Launcher"
} else {
    Say "Launcher not found at $Launcher (skipped)"
}

if (Test-Path $InstallDir) {
    Remove-Item -Recurse -Force -Path $InstallDir
    Say "Removed $InstallDir"
} else {
    Say "Install directory not found at $InstallDir (skipped)"
}

Say 'Uninstalled successfully.'
