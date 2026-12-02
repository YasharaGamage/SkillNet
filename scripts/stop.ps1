[CmdletBinding()]
param([ValidateRange(1, 120)][int]$StopTimeoutSeconds = 30)
. (Join-Path $PSScriptRoot 'common.ps1')
$ErrorActionPreference = 'Stop'
try {
    Write-SkillNetMessage 'SkillNet shutdown' Heading
    Assert-SkillNetDockerCli
    if (-not (Test-SkillNetEngine)) { throw 'Docker Engine is unavailable; container shutdown cannot be verified. Start Docker Desktop manually and retry.' }
    # Do not stop a dependency if its dependent container could not be stopped.
    foreach ($name in @('skillnet-frontend', 'skillnet-backend', 'skillnet-db')) {
        $state = Get-SkillNetContainer $name
        if ($state.Status -in @('exited', 'created')) { Write-SkillNetMessage "$name is already stopped." OK; continue }
        if ($state.Status -in @('paused', 'removing', 'dead')) { throw "$name is $($state.Status); resolve that state manually before shutdown." }
        Write-SkillNetMessage $name STOPPING
        $result = Invoke-SkillNetDocker -Arguments @('container', 'stop', '--time', [string]$StopTimeoutSeconds, $name) -TimeoutSeconds ($StopTimeoutSeconds + 15)
        if ($result.ExitCode -ne 0) { throw "Could not stop $name (exit $($result.ExitCode)). Dependencies were left running." }
        $state = Get-SkillNetContainer $name
        if ($state.Running -or $state.Status -notin @('exited', 'created')) { throw "$name did not remain stopped. Check its restart policy manually." }
        Write-SkillNetMessage "$name is stopped." OK
    }
    Write-SkillNetMessage 'SkillNet stopped. Containers and database data are preserved.' OK
    exit 0
}
catch { Write-SkillNetMessage $_.Exception.Message FAILED; exit 1 }
