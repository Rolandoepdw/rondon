# =============================================================================
# Rondon - Revision reproducible en una copia temporal
# =============================================================================
# Uso:
#   powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-06_primera_auditoria\tools\run_review.ps1
#   powershell ... -SkipBaseTests
#   powershell ... -KeepTemp
#
# Por que una copia temporal:
#   AppDatabase usa getDatabasesPath() de sqflite_common_ffi, que en escritorio
#   apunta a <cwd>/.dart_tool/sqflite_common_ffi/databases/rondon.db. Los tests
#   del proyecto borran esa base. Si se ejecutan en el repo mientras la app esta
#   abierta, el borrado falla y los tests pueden fallar o tocar datos reales.
#   Esta copia aisla la ejecucion y evita ese riesgo.
# =============================================================================
[CmdletBinding()]
param(
  [switch]$SkipBaseTests,
  [switch]$KeepTemp
)

$ErrorActionPreference = 'Stop'

$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
$probes = Join-Path $PSScriptRoot 'probes'
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$dest = Join-Path $env:TEMP "rondon_review_$stamp"
$log = Join-Path $dest 'review_run.log'
$failures = @()

function Write-Section([string]$text) {
  Write-Host ''
  Write-Host "===== $text =====" -ForegroundColor Cyan
}

function Invoke-FlutterStep([string]$name, [string[]]$arguments) {
  Write-Section $name
  & flutter @arguments 2>&1 | Tee-Object -FilePath $log -Append
  if ($LASTEXITCODE -ne 0) {
    $script:failures += $name
    Write-Host ("FALLO: {0} (exit {1})" -f $name, $LASTEXITCODE) -ForegroundColor Red
  }
}

Write-Section "Preparando copia temporal"
Write-Host "Origen : $repo"
Write-Host "Destino: $dest"

if (Test-Path $dest) { Remove-Item -Recurse -Force $dest }
New-Item -ItemType Directory -Force -Path $dest | Out-Null

# Copia sin artefactos de build ni la propia documentacion.
$roboArgs = @(
  $repo, $dest, '/E',
  '/XD', '.git', 'build', '.dart_tool', '.idea', 'android', 'ios', 'web', 'windows', 'macos', 'linux', 'rondon_doc',
  '/XF', '.flutter-plugins-dependencies', '*.iml',
  '/NFL', '/NDL', '/NJH', '/NJS'
)
& robocopy @roboArgs | Out-Null
$roboExit = $LASTEXITCODE
if ($roboExit -ge 8) {
  throw "robocopy fallo con codigo $roboExit"
}

Push-Location $dest
try {
  Invoke-FlutterStep 'flutter pub get' @('pub', 'get')
  Invoke-FlutterStep 'flutter analyze' @('analyze', '--no-pub')

  if (-not $SkipBaseTests) {
    Invoke-FlutterStep 'Suite base del proyecto' @('test', '--no-pub')
  }

  Write-Section "Copiando sondas de revision"
  $probeDest = Join-Path $dest 'test\revisions'
  New-Item -ItemType Directory -Force -Path $probeDest | Out-Null
  Copy-Item (Join-Path $probes '*.dart') $probeDest -Force
  Get-ChildItem $probeDest | ForEach-Object { Write-Host "  $($_.Name)" }

  # La copia es temporal: el harness puede borrar su base sin riesgo.
  $env:RONDON_REVIEW_ALLOW_DB = '1'
  Invoke-FlutterStep 'Sondas y auditoria de invariantes' @('test', '--no-pub', 'test/revisions')
}
finally {
  Pop-Location
}

$logCopy = Join-Path $PSScriptRoot 'last_run.log'
if (Test-Path $log) {
  Copy-Item $log $logCopy -Force
  Write-Host ''
  Write-Host "Log guardado en: $logCopy" -ForegroundColor Green
}

if (-not $KeepTemp) {
  Remove-Item -Recurse -Force $dest -ErrorAction SilentlyContinue
} else {
  Write-Host "Copia conservada en: $dest" -ForegroundColor Yellow
}

Write-Section "Resumen"
if ($failures.Count -eq 0) {
  Write-Host 'Todo paso.' -ForegroundColor Green
  exit 0
}

Write-Host 'Pasos con fallo:' -ForegroundColor Red
$failures | ForEach-Object { Write-Host ("  - {0}" -f $_) -ForegroundColor Red }
Write-Host 'Revisa el log para el detalle.' -ForegroundColor Yellow
exit 1
