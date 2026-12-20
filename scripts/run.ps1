# Starts the prebuilt console-x engine and FastAPI front-end on Windows.
param()

$ErrorActionPreference = 'Stop'

$Root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path

$ArchRaw = if ($env:PROCESSOR_ARCHITECTURE) { $env:PROCESSOR_ARCHITECTURE } else { '' }
if (($ArchRaw -eq 'x86' -or -not $ArchRaw) -and $env:PROCESSOR_ARCHITEW6432) { $ArchRaw = $env:PROCESSOR_ARCHITEW6432 }
if (-not $ArchRaw) { try { $ArchRaw = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString() } catch { $ArchRaw = '' } }
switch ($ArchRaw.ToUpperInvariant()) {
    'AMD64' { $Arch = 'amd64' }
    'ARM64' { $Arch = 'arm64' }
    default { throw "[console-x] ERROR: unsupported architecture: $ArchRaw" }
}

$EngineExe = Join-Path $Root "bin\encore-windows-$Arch.exe"
if (-not (Test-Path $EngineExe)) { throw "[console-x] ERROR: engine binary not found: $EngineExe" }

$PythonExe = $null
if ($env:PYTHON_BIN -and (Test-Path $env:PYTHON_BIN)) {
    $PythonExe = $env:PYTHON_BIN
} elseif (Test-Path (Join-Path $Root 'frontend\.venv\Scripts\python.exe')) {
    $PythonExe = Join-Path $Root 'frontend\.venv\Scripts\python.exe'
} else {
    $cmd = Get-Command python -ErrorAction SilentlyContinue
    if ($cmd) { $PythonExe = $cmd.Source }
}
if (-not $PythonExe) { throw '[console-x] ERROR: Python 3.10+ is required' }

$EngineAddr = if ($env:ENGINE_ADDR) { $env:ENGINE_ADDR } else { '127.0.0.1:8081' }
$FrontendHost = if ($env:FRONTEND_HOST) { $env:FRONTEND_HOST } else { '127.0.0.1' }
$FrontendPort = if ($env:FRONTEND_PORT) { $env:FRONTEND_PORT } else { '8080' }
$DataDir = if ($env:DATA_DIR) { $env:DATA_DIR } else { Join-Path $Root 'data' }
$EngineUrl = if ($env:ENGINE_URL) { $env:ENGINE_URL } else { "http://$EngineAddr" }

New-Item -ItemType Directory -Force -Path $DataDir | Out-Null

$env:ENGINE_ADDR = $EngineAddr
$env:DATA_DIR = $DataDir
$env:ENGINE_URL = $EngineUrl
$env:FRONTEND_HOST = $FrontendHost
$env:FRONTEND_PORT = $FrontendPort

Write-Host "[console-x] Starting engine on http://$EngineAddr (data: $DataDir)"
$engine = Start-Process -FilePath $EngineExe -PassThru -NoNewWindow

try {
    Write-Host "[console-x] Starting front-end on http://${FrontendHost}:${FrontendPort}"
    $frontend = Start-Process -FilePath $PythonExe -ArgumentList @((Join-Path $Root 'frontend\app.py')) -PassThru -NoNewWindow

    Write-Host ''
    Write-Host "Dashboard ready: http://${FrontendHost}:${FrontendPort}"
    Write-Host 'Press Ctrl+C to stop both processes.'

    Wait-Process -Id $frontend.Id
} finally {
    if ($frontend -and -not $frontend.HasExited) { Stop-Process -Id $frontend.Id -Force -ErrorAction SilentlyContinue }
    if ($engine -and -not $engine.HasExited) { Stop-Process -Id $engine.Id -Force -ErrorAction SilentlyContinue }
}
