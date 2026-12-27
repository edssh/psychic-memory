# One-line installer for console-x on Windows (prebuilt binaries).
#
# Usage (PowerShell):
#   irm https://raw.githubusercontent.com/edssh/psychic-memory/main/install.ps1 | iex
#
# Optional environment overrides:
#   CONSOLE_X_REPO, CONSOLE_X_REF, CONSOLE_X_HOME, CONSOLE_X_BIN_DIR,
#   CONSOLE_X_SRC, CONSOLE_X_NODE_VERSION (default: 25),
#   CONSOLE_X_NVM_VERSION (default: 1.2.2), CONSOLE_X_SKIP_NVM=1.

$ErrorActionPreference = 'Stop'

function Say([string]$Message) { Write-Host "[console-x] $Message" }
function Die([string]$Message) { throw "[console-x] ERROR: $Message" }

$RepoUrl = if ($env:CONSOLE_X_REPO) { $env:CONSOLE_X_REPO } else { 'https://github.com/edssh/psychic-memory.git' }
$Ref = if ($env:CONSOLE_X_REF) { $env:CONSOLE_X_REF } else { 'main' }
$LocalAppData = if ($env:LOCALAPPDATA) { $env:LOCALAPPDATA } else { Join-Path $HOME 'AppData\Local' }
$InstallDir = if ($env:CONSOLE_X_HOME) { $env:CONSOLE_X_HOME } else { Join-Path $LocalAppData 'console-x' }
$LauncherDir = if ($env:CONSOLE_X_BIN_DIR) { $env:CONSOLE_X_BIN_DIR } else { Join-Path $InstallDir 'bin' }
$SrcOverride = if ($env:CONSOLE_X_SRC) { $env:CONSOLE_X_SRC } else { '' }
$NodeVersion = if ($env:CONSOLE_X_NODE_VERSION) { $env:CONSOLE_X_NODE_VERSION } else { '25' }
$NvmVersion = if ($env:CONSOLE_X_NVM_VERSION) { $env:CONSOLE_X_NVM_VERSION } else { '1.2.2' }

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

function Test-IsAdministrator {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Update-ProcessEnvironment {
    $machinePath = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $parts = @()
    if ($machinePath) { $parts += $machinePath }
    if ($userPath) { $parts += $userPath }
    if ($parts.Count -gt 0) { $env:Path = ($parts -join ';') }
    foreach ($name in @('NVM_HOME', 'NVM_SYMLINK')) {
        $userVal = [Environment]::GetEnvironmentVariable($name, 'User')
        $machineVal = [Environment]::GetEnvironmentVariable($name, 'Machine')
        if ($userVal) {
            [Environment]::SetEnvironmentVariable($name, $userVal, 'Process')
        } elseif ($machineVal) {
            [Environment]::SetEnvironmentVariable($name, $machineVal, 'Process')
        }
    }
}

function Add-UserPathEntry([string]$Entry) {
    if (-not $Entry) { return }
    $trimmed = $Entry.TrimEnd('\')
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $segments = @()
    if ($userPath) {
        $segments = @($userPath -split ';' | Where-Object { $_ -and $_.TrimEnd('\') -ne $trimmed })
    }
    if ($segments -notcontains $Entry) { $segments += $Entry }
    [Environment]::SetEnvironmentVariable('Path', ($segments -join ';'), 'User')
    $processParts = @()
    if ($env:Path) {
        $processParts = @($env:Path -split ';' | Where-Object { $_ -and $_.TrimEnd('\') -ne $trimmed })
    }
    if ($processParts -notcontains $Entry) { $processParts += $Entry }
    $env:Path = ($processParts -join ';')
}

function Get-NvmHome {
    if ($env:NVM_HOME) { return $env:NVM_HOME }
    $appData = if ($env:APPDATA) { $env:APPDATA } else { Join-Path $HOME 'AppData\Roaming' }
    return (Join-Path $appData 'nvm')
}

function Get-NvmCommand {
    $cmd = Get-Command 'nvm.exe' -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $cmd = Get-Command 'nvm' -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $candidate = Join-Path (Get-NvmHome) 'nvm.exe'
    if (Test-Path -LiteralPath $candidate) { return $candidate }
    return $null
}

function Install-NvmWindows {
    $winget = Get-Command 'winget' -ErrorAction SilentlyContinue
    if ($winget) {
        Say 'nvm-windows not found; installing via winget (CoreyButler.NVMforWindows)...'
        & $winget.Source install --id CoreyButler.NVMforWindows --exact --silent --accept-package-agreements --accept-source-agreements
        Update-ProcessEnvironment
        if (Get-NvmCommand) { return }
        Say 'winget install did not provide nvm; falling back to pinned nvm-windows archive.'
    }
    $nvmHome = Get-NvmHome
    $symlink = if ($env:NVM_SYMLINK) { $env:NVM_SYMLINK } else { Join-Path $env:ProgramFiles 'nodejs' }
    Say "Installing nvm-windows $NvmVersion into $nvmHome"
    New-Item -ItemType Directory -Force -Path $nvmHome | Out-Null
    $zip = Join-Path $env:TEMP "nvm-noinstall-$NvmVersion.zip"
    $baseUrl = if ($env:CONSOLE_X_NVM_URL) { $env:CONSOLE_X_NVM_URL } else { "https://github.com/nvm-windows/nvm/releases/download/$NvmVersion" }
    $zipUrl = "$baseUrl/nvm-noinstall.zip"
    try {
        Invoke-WebRequest -Uri $zipUrl -OutFile $zip -UseBasicParsing
    } catch {
        Die "failed to download nvm-windows from $zipUrl : $($_.Exception.Message)"
    }
    Expand-Archive -Path $zip -DestinationPath $nvmHome -Force
    Remove-Item -Force $zip -ErrorAction SilentlyContinue
    if (-not (Test-Path -LiteralPath (Join-Path $nvmHome 'nvm.exe'))) {
        $found = Get-ChildItem -LiteralPath $nvmHome -Filter 'nvm.exe' -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $found) { Die "nvm.exe not found after extracting $zipUrl" }
        $nested = Split-Path -Parent $found.FullName
        if ($nested.TrimEnd('\') -ne $nvmHome.TrimEnd('\')) {
            Copy-Item -Path (Join-Path $nested '*') -Destination $nvmHome -Recurse -Force
        }
    }
    $settings = @(
        "root: $nvmHome"
        "path: $symlink"
        'arch: 64'
        'proxy: none'
    )
    Set-Content -Path (Join-Path $nvmHome 'settings.txt') -Value $settings -Encoding ASCII
    [Environment]::SetEnvironmentVariable('NVM_HOME', $nvmHome, 'User')
    [Environment]::SetEnvironmentVariable('NVM_SYMLINK', $symlink, 'User')
    $env:NVM_HOME = $nvmHome
    $env:NVM_SYMLINK = $symlink
    Add-UserPathEntry $nvmHome
    Add-UserPathEntry $symlink
}

function Invoke-ElevatedNvmUse([string]$NvmExe, [string]$Version) {
    if (Test-IsAdministrator) { return $false }
    Say 'nvm use requires Administrator to create the Node.js symlink; requesting elevated nvm use...'
    try {
        $proc = Start-Process -FilePath $NvmExe -ArgumentList @('use', $Version) -Verb RunAs -Wait -PassThru -ErrorAction Stop
        return ($proc.ExitCode -eq 0)
    } catch {
        Say "Elevated nvm use failed: $($_.Exception.Message)"
        return $false
    }
}

function Ensure-NodeRuntime {
    if ($env:CONSOLE_X_SKIP_NVM -eq '1') {
        Say 'CONSOLE_X_SKIP_NVM=1 set; skipping nvm/Node.js setup.'
        return
    }
    $version = $NodeVersion
    Update-ProcessEnvironment
    $nvmExe = Get-NvmCommand
    if (-not $nvmExe) {
        Install-NvmWindows
        Update-ProcessEnvironment
        $nvmExe = Get-NvmCommand
        if (-not $nvmExe) { Die 'nvm-windows installation failed: nvm command not found' }
    }
    Say "Ensuring Node.js $version via nvm-windows..."
    & $nvmExe install $version
    if ($LASTEXITCODE -ne 0) { Die "nvm install $version failed with exit code $LASTEXITCODE" }
    & $nvmExe use $version
    if ($LASTEXITCODE -ne 0) {
        if (Invoke-ElevatedNvmUse $nvmExe $version) {
            Say 'Elevated nvm use completed.'
        } else {
            Die "nvm use $version failed. Run the installer from an elevated PowerShell (Run as Administrator) so nvm-windows can create the Node.js symlink."
        }
    }
    $symlink = $env:NVM_SYMLINK
    if (-not $symlink) { $symlink = [Environment]::GetEnvironmentVariable('NVM_SYMLINK', 'User') }
    if ($symlink) { Add-UserPathEntry $symlink }
    Update-ProcessEnvironment

    $major = ($version.TrimStart('v') -split '\.')[0]
    $expectedPrefix = "v$major."
    $nodeExe = $null
    $nodeCmd = Get-Command 'node.exe' -ErrorAction SilentlyContinue
    if (-not $nodeCmd) { $nodeCmd = Get-Command 'node' -ErrorAction SilentlyContinue }
    if ($nodeCmd) { $nodeExe = $nodeCmd.Source }
    $foundVersion = ''
    if ($nodeExe) {
        try { $foundVersion = ((& $nodeExe -v 2>$null | Select-Object -First 1) -as [string]).Trim() } catch { $foundVersion = '' }
    }
    if (-not $foundVersion -or -not $foundVersion.StartsWith($expectedPrefix)) {
        $nvmHome = Get-NvmHome
        $candidates = @()
        if (Test-Path -LiteralPath $nvmHome) {
            $candidates = @(Get-ChildItem -LiteralPath $nvmHome -Directory -Filter "v$major.*" -ErrorAction SilentlyContinue | Sort-Object Name -Descending | ForEach-Object { Join-Path $_.FullName 'node.exe' } | Where-Object { Test-Path -LiteralPath $_ })
        }
        if ($candidates.Count -gt 0) {
            $nodeExe = $candidates[0]
            try { $foundVersion = ((& $nodeExe -v 2>$null | Select-Object -First 1) -as [string]).Trim() } catch { $foundVersion = '' }
        }
    }
    if (-not $nodeExe -or -not $foundVersion -or -not $foundVersion.StartsWith($expectedPrefix)) {
        Die "expected Node.js $expectedPrefix after nvm setup, found: $foundVersion"
    }
    Say "Node.js runtime ready: $foundVersion ($nodeExe)"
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
$content = "@echo off`r`nif not defined ENGINE_ADDR set `"ENGINE_ADDR=127.0.0.1:18723`"`r`nif not defined DATA_DIR set `"DATA_DIR=$Src\data`"`r`n`"$Binary`" %*`r`n"
Set-Content -Path $Launcher -Value $content -Encoding ASCII

$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if (-not $userPath) { $userPath = '' }
$segments = $userPath -split ';' | Where-Object { $_ -and $_.TrimEnd('\') -ne $LauncherDir.TrimEnd('\') }
$newPath = if ($segments) { ($segments + $LauncherDir) -join ';' } else { $LauncherDir }
[Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
if (($env:Path -split ';') -notcontains $LauncherDir) { $env:Path = "$env:Path;$LauncherDir" }

Ensure-NodeRuntime

Say 'Installed successfully.'
Write-Host ''
Write-Host 'Start the console with:'
Write-Host '  console-x'
Write-Host ''
Write-Host 'Background daemon: one console-x serve instance stays listening on the configured channel.'
Write-Host '  console-x              # run all embedded labs against the running daemon'
Write-Host '  console-x serve        # API server only, stays listening'
Write-Host '  console-x lab all      # same lab sequence as a client'
Write-Host '  console-x lab check    # show Node/lab prerequisites'
Write-Host ''
Write-Host 'Engine API: http://127.0.0.1:18723'

if ($env:CONSOLE_X_NO_RUN -eq '1') {
    Say 'CONSOLE_X_NO_RUN=1 set; skipping automatic default run.'
} else {
    Say 'Starting default run (console-x lab all)...'
    & $Launcher
    exit $LASTEXITCODE
}
