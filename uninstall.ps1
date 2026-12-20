# One-line uninstaller for console-x on Windows.
#
# Usage (PowerShell):
#   irm https://raw.githubusercontent.com/edssh/psychic-memory/main/uninstall.ps1 | iex
#
# Optional environment overrides:
#   CONSOLE_X_HOME, CONSOLE_X_BIN_DIR (ESCAVE_HOME / ESCAVE_BIN_DIR legacy).

$ErrorActionPreference = 'Stop'

function Say([string]$Message) { Write-Host "[console-x] $Message" }
function Die([string]$Message) { throw "[console-x] ERROR: $Message" }

$LocalAppData = if ($env:LOCALAPPDATA) { $env:LOCALAPPDATA } else { Join-Path $HOME 'AppData\Local' }
$InstallDir = if ($env:CONSOLE_X_HOME) { $env:CONSOLE_X_HOME } elseif ($env:ESCAVE_HOME) { $env:ESCAVE_HOME } else { Join-Path $LocalAppData 'console-x' }
$LauncherDir = if ($env:CONSOLE_X_BIN_DIR) { $env:CONSOLE_X_BIN_DIR } elseif ($env:ESCAVE_BIN_DIR) { $env:ESCAVE_BIN_DIR } else { Join-Path $InstallDir 'bin' }
$Launcher = Join-Path $LauncherDir 'console-x.cmd'

$full = [IO.Path]::GetFullPath($InstallDir).TrimEnd('\')
$root = [IO.Path]::GetPathRoot($full).TrimEnd('\')
$profilePath = if ($env:USERPROFILE) { [IO.Path]::GetFullPath($env:USERPROFILE).TrimEnd('\') } else { '' }
if (-not $full -or $full -eq $root -or ($profilePath -and $full -eq $profilePath)) {
    Die "refusing to remove unsafe install path: $InstallDir"
}

$ProcessRoots = @($InstallDir)
if (Test-Path $Launcher) {
    $raw = Get-Content -Path $Launcher -Raw -ErrorAction SilentlyContinue
    if ($raw -match '-File "(.+?)\\scripts\\run\.ps1"') {
        $ProcessRoots += $Matches[1]
    }
}

Say 'Stopping running console-x processes'
$procs = Get-CimInstance Win32_Process -ErrorAction SilentlyContinue | Where-Object {
    if (-not $_.CommandLine) { return $false }
    $cmdLine = $_.CommandLine
    foreach ($r in $ProcessRoots) {
        if (-not $r) { continue }
        if ($cmdLine -like "*$r*scripts\run.ps1*" -or
            $cmdLine -like "*$r*frontend\app.py*" -or
            $cmdLine -like "*$r*bin\encore-windows-*") {
            return $true
        }
    }
    return $false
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

$LegacyLauncher = Join-Path $LauncherDir 'escave-console.cmd'
if (Test-Path $LegacyLauncher) {
    Remove-Item -Force -Path $LegacyLauncher
    Say "Removed legacy launcher $LegacyLauncher"
}

if (Test-Path $InstallDir) {
    Remove-Item -Recurse -Force -Path $InstallDir
    Say "Removed $InstallDir"
} else {
    Say "Install directory not found at $InstallDir (skipped)"
}

$LegacyInstall = Join-Path $LocalAppData 'escave'
if ($LegacyInstall -ne $InstallDir -and (Test-Path $LegacyInstall)) {
    Remove-Item -Recurse -Force -Path $LegacyInstall
    Say "Removed legacy install directory $LegacyInstall"
}

Say 'Uninstalled successfully.'
