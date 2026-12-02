[CmdletBinding()]
param(
    [ValidateRange(1, 600)][int]$EngineTimeoutSeconds = 180,
    [ValidateRange(1, 600)][int]$SqlTimeoutSeconds = 120,
    [ValidateRange(1, 600)][int]$HttpTimeoutSeconds = 60,
    [ValidateRange(1, 120)][int]$StopTimeoutSeconds = 30,
    [switch]$NoBrowser
)
$ErrorActionPreference = 'Stop'
try {
    & (Join-Path $PSScriptRoot 'stop.ps1') -StopTimeoutSeconds $StopTimeoutSeconds
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    & (Join-Path $PSScriptRoot 'start.ps1') -EngineTimeoutSeconds $EngineTimeoutSeconds -SqlTimeoutSeconds $SqlTimeoutSeconds -HttpTimeoutSeconds $HttpTimeoutSeconds -NoBrowser:$NoBrowser
    exit $LASTEXITCODE
}
catch { Write-Host '[FAILED] Restart could not complete. No further operations were attempted.' -ForegroundColor Red; exit 1 }
