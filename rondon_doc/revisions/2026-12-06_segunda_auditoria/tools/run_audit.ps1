# =============================================================================
# Rondon - Segunda auditoria: analyzer, suite base y sondas
# =============================================================================
# Uso:
#   powershell -ExecutionPolicy Bypass -File .\rondon_doc\revisions\2026-12-06_segunda_auditoria\tools\run_audit.ps1
#
# Las sondas usan AppDatabase.databasePathOverride y un directorio temporal,
# asi que no tocan la base real. La suite base tambien usa DbHarness temporal.
# =============================================================================
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
$probes = Join-Path $PSScriptRoot 'probes'
$log = Join-Path $PSScriptRoot 'last_run.log'
$failures = @()

function Write-Section([string]$text) {
  Write-Host ''
  Write-Host "===== $text =====" -ForegroundColor Cyan
}

function Invoke-Step([string]$name, [string[]]$arguments) {
  Write-Section $name
  & flutter @arguments 2>&1 | Tee-Object -FilePath $log -Append
  if ($LASTEXITCODE -ne 0) {
    $script:failures += $name
    Write-Host ("FALLO: {0} (exit {1})" -f $name, $LASTEXITCODE) -ForegroundColor Red
  }
}

Push-Location $repo
try {
  Invoke-Step 'flutter analyze' @('analyze', '--no-pub')
  Invoke-Step 'Suite base' @('test', '--no-pub')
  Invoke-Step 'Sondas de la segunda auditoria' @('test', '--no-pub', $probes)
}
finally {
  Pop-Location
}

Write-Section 'Resumen'
if ($failures.Count -eq 0) {
  Write-Host 'Todo paso.' -ForegroundColor Green
  Write-Host "Log: $log"
  exit 0
}
Write-Host 'Pasos con fallo:' -ForegroundColor Red
$failures | ForEach-Object { Write-Host ("  - {0}" -f $_) -ForegroundColor Red }
Write-Host "Log: $log" -ForegroundColor Yellow
exit 1
