[CmdletBinding()]
param()
. (Join-Path $PSScriptRoot 'common.ps1')
$ErrorActionPreference = 'Stop'
try {
    Write-SkillNetMessage 'SkillNet status' Heading
    Assert-SkillNetDockerCli
    if (-not (Test-SkillNetEngine)) { throw 'Docker Engine is unavailable. Container status is unknown; status does not launch Docker Desktop.' }
    $rows = @()
    $unavailable = $false
    foreach ($name in $script:SkillNetContainers) {
        try { $state = Get-SkillNetContainer $name }
        catch {
            $rows += [pscustomobject]@{ Container = $name; State = 'unavailable'; Uptime = '-'; Ports = '-'; Availability = 'unknown' }
            $unavailable = $true
            continue
        }
        $uptime = '-'
        if ($state.Running) {
            $elapsed = [DateTimeOffset]::UtcNow - [DateTimeOffset]::Parse($state.StartedAt)
            $uptime = '{0}d {1:00}:{2:00}:{3:00}' -f $elapsed.Days, $elapsed.Hours, $elapsed.Minutes, $elapsed.Seconds
        }
        $ports = @()
        if ($null -ne $state.Ports) {
            foreach ($entry in $state.Ports.PSObject.Properties) {
                if ($null -eq $entry.Value) { $ports += ($entry.Name + ' (unpublished)'); continue }
                foreach ($binding in @($entry.Value)) {
                    if ($null -ne $binding) { $ports += ('{0}:{1}->{2}' -f $binding.HostIp, $binding.HostPort, $entry.Name) }
                }
            }
        }
        $availability = 'not running'
        if ($state.Running) {
            $available = switch ($name) {
                'skillnet-db' { Test-SkillNetSql }
                'skillnet-backend' { Test-SkillNetApi -BaseUrl $script:SkillNetBackendUrl }
                'skillnet-frontend' { (Test-SkillNetFrontend) -and (Test-SkillNetApi -BaseUrl $script:SkillNetFrontendUrl) }
            }
            $availability = if ($available) { 'reachable' } else { 'not ready / probe failed' }
            if (-not $available) { $unavailable = $true }
        }
        else { $unavailable = $true }
        $rows += [pscustomobject]@{ Container = $name; State = $state.Status; Uptime = $uptime; Ports = ($ports -join ', '); Availability = $availability }
    }
    $rows | Format-Table -AutoSize -Wrap | Out-Host
    Write-SkillNetMessage 'Reachability does not verify SkillNetDemoDB permissions, schema, reference data or authenticated workflows.'
    if ($unavailable) { Write-SkillNetMessage 'One or more SkillNet services are stopped, unavailable or not ready.' FAILED; exit 1 }
    Write-SkillNetMessage 'All three service probes passed.' OK
    exit 0
}
catch { Write-SkillNetMessage $_.Exception.Message FAILED; exit 1 }
