[CmdletBinding()]
param(
    [ValidateRange(1, 600)][int]$EngineTimeoutSeconds = 180,
    [ValidateRange(1, 600)][int]$SqlTimeoutSeconds = 120,
    [ValidateRange(1, 600)][int]$HttpTimeoutSeconds = 60,
    [switch]$NoBrowser
)
. (Join-Path $PSScriptRoot 'common.ps1')
$ErrorActionPreference = 'Stop'
try {
    Write-SkillNetMessage 'SkillNet startup' Heading
    Assert-SkillNetDockerCli
    if (-not (Test-SkillNetEngine)) {
        Start-SkillNetDesktop
        Wait-SkillNetCheck -Description 'Docker Engine' -TimeoutSeconds $EngineTimeoutSeconds -Check {
            param($remaining)
            Test-SkillNetEngine -TimeoutSeconds ([Math]::Min(5, $remaining))
        }
    }
    Write-SkillNetMessage 'Docker Engine is available.' OK
    # Complete preflight before starting any container.
    foreach ($name in $script:SkillNetContainers) { $null = Get-SkillNetContainer $name }
    Start-SkillNetContainer 'skillnet-db'
    Write-SkillNetMessage 'Waiting for the SQL Server readiness signal.' STARTING
    Wait-SkillNetCheck -Description 'SQL Server readiness' -TimeoutSeconds $SqlTimeoutSeconds -Check {
        param($remaining)
        Test-SkillNetSql -TimeoutSeconds ([Math]::Min(10, $remaining))
    }
    Write-SkillNetMessage 'SQL Server reports ready for client connections.' OK
    Start-SkillNetContainer 'skillnet-backend'
    Write-SkillNetMessage 'Waiting for the backend authentication endpoint.' STARTING
    Wait-SkillNetCheck -Description 'backend HTTP authentication challenge' -TimeoutSeconds $HttpTimeoutSeconds -Check {
        param($remaining)
        Test-SkillNetApi -BaseUrl $script:SkillNetBackendUrl -TimeoutSeconds ([Math]::Min(3, $remaining))
    }
    Write-SkillNetMessage 'Backend HTTP authentication endpoint is reachable.' OK
    Start-SkillNetContainer 'skillnet-frontend'
    Write-SkillNetMessage 'Waiting for the frontend.' STARTING
    Wait-SkillNetCheck -Description 'frontend HTML response' -TimeoutSeconds $HttpTimeoutSeconds -Check {
        param($remaining)
        Test-SkillNetFrontend -TimeoutSeconds ([Math]::Min(3, $remaining))
    }
    Write-SkillNetMessage 'Checking frontend-to-backend proxy connectivity.' STARTING
    Wait-SkillNetCheck -Description 'frontend backend proxy' -TimeoutSeconds $HttpTimeoutSeconds -Check {
        param($remaining)
        Test-SkillNetApi -BaseUrl $script:SkillNetFrontendUrl -TimeoutSeconds ([Math]::Min(3, $remaining))
    }
    Write-SkillNetMessage "Frontend and API proxy are reachable: $script:SkillNetFrontendUrl" OK
    Write-SkillNetMessage 'Database-backed application readiness is not verified. Sign in manually to verify the complete workflow.'
    if (-not $NoBrowser) { Open-SkillNetBrowser }
    exit 0
}
catch {
    Write-SkillNetMessage $_.Exception.Message FAILED
    Write-SkillNetMessage 'Startup stopped. Containers already running were preserved; use Stop-SkillNet if you want to stop them.'
    exit 1
}
